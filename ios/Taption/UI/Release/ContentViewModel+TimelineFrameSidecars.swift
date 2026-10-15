import CoreGraphics
import Foundation

/// rev430 atomic E: pure builders that turn the persisted frame records back into
/// the app's own model + index types, so a reopen (and the focused tests) can
/// hydrate the frame arrays and prewarm `FrameClockSegmentIndex` /
/// `NLEMulticlipTimelinePlanner.SyncedClipIndex` directly from the sidecar without
/// re-projecting seconds → frames. Kept view-model-free for device-free testing.
nonisolated enum TimelineFrameSidecarIndexBuilder {
    typealias SubtitleFrameRecord = AISSProjectTimelineFrameSidecarStore.SubtitleFrameRecord
    typealias ClipFrameRecord = AISSProjectTimelineFrameSidecarStore.ClipFrameRecord

    /// The persisted half-open `[startFrame, endFrame)` ranges as the closed-range
    /// form `FrameClockSegmentIndex` expects (its containment treats `upperBound`
    /// as exclusive, matching `FrameClockSync.segmentFrameRange`).
    static func subtitleFrameRanges(from records: [SubtitleFrameRecord]) -> [ClosedRange<Int>] {
        records.map {
            max(0, $0.startFrame)...max(0, $0.endFrame)
        }
    }

    /// Reconstructs subtitle segments carrying the persisted stable id + timing.
    /// Seconds are derived back from the frame grid so the row identity/order is
    /// exactly what was saved.
    static func subtitleSegments(from records: [SubtitleFrameRecord], fps: Double) -> [SubtitleSegment] {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        return records.map { record in
            SubtitleSegment(
                id: UUID(uuidString: record.id) ?? UUID(),
                index: record.index,
                start: SubtitleTimeEditing.signedTime(
                    for: record.startFrame,
                    fps: normalizedFPS
                ),
                end: SubtitleTimeEditing.signedTime(
                    for: record.endFrame,
                    fps: normalizedFPS
                ),
                text: record.text,
                speaker: record.speaker,
                speakerLineAssignments: record.speakerLineAssignments,
                speakerAvatarLinePerformances: record.speakerAvatarLinePerformances,
                isGap: record.isGap,
                source: record.source
            )
        }
    }

    /// Builds the subtitle frame index directly from the persisted ranges (the
    /// `init(subtitles:frameRanges:)` seam), avoiding a fresh seconds → frame pass.
    static func subtitleFrameIndex(
        from records: [SubtitleFrameRecord],
        fps: Double
    ) -> FrameClockSegmentIndex {
        FrameClockSegmentIndex(
            subtitles: subtitleSegments(from: records, fps: fps),
            frameRanges: subtitleFrameRanges(from: records)
        )
    }

    /// Reconstructs the mapped clips (frame-native) from the persisted records.
    /// Every derived field is produced exactly the way `FinalCutProjectImport`
    /// `reconstruct` would, so a fast-path clip is byte-for-byte equal to the
    /// canonical slow-path clip: `sourceStart`/`sourceEnd` seconds are passed
    /// explicitly (frame-derived), and `sourceSize` is `nil` — not `.zero` — when
    /// the record carries no dimensions (reconstruct always leaves it `nil`).
    static func clips(from records: [ClipFrameRecord]) -> [AISSProjectMappedClip] {
        records.map { record in
            let sourceFPS = record.sourceFPS.framesPerSecond
            let trimmedSourceFrameCount = max(0, record.sourceEndFrame - record.sourceStartFrame)
            let sourceSize: CGSize? = record.sourceWidth > 0 && record.sourceHeight > 0
                ? CGSize(width: record.sourceWidth, height: record.sourceHeight)
                : nil
            return AISSProjectMappedClip(
                id: record.id,
                timelineTrackID: record.trackID,
                timelineTrackType: record.trackType,
                timelineTrackOrder: record.trackOrder,
                order: record.order,
                kind: MediaAssetKind(rawValue: record.kind) ?? .video,
                sourceURL: record.sourceRef.flatMap { URL(string: $0) },
                displayName: record.displayName,
                timelineStartFrame: record.timelineStartFrame,
                timelineEndFrame: record.timelineEndFrame,
                timelineStart: FrameClockSync.time(for: record.timelineStartFrame, fps: sourceFPS),
                timelineEnd: FrameClockSync.time(for: record.timelineEndFrame, fps: sourceFPS),
                sourceFrameCount: trimmedSourceFrameCount,
                sourceDuration: FrameClockSync.time(for: trimmedSourceFrameCount, fps: sourceFPS),
                sourceStartFrame: record.sourceStartFrame,
                sourceEndFrame: record.sourceEndFrame,
                sourceStart: FrameClockSync.time(for: record.sourceStartFrame, fps: sourceFPS),
                sourceEnd: FrameClockSync.time(for: record.sourceEndFrame, fps: sourceFPS),
                sourceMediaFrameCount: record.sourceMediaFrameCount,
                fps: sourceFPS,
                sourceSize: sourceSize,
                sourceInstanceID: record.sourceInstanceID
            )
        }
    }

    /// Prewarms the synced-clip index directly from the persisted clip frames.
    static func clipIndex(from records: [ClipFrameRecord]) -> NLEMulticlipTimelinePlanner.SyncedClipIndex {
        NLEMulticlipTimelinePlanner.SyncedClipIndex(clips: clips(from: records))
    }
}

extension ContentViewModel {
    typealias TimelineFrameSidecarStore = AISSProjectTimelineFrameSidecarStore

    /// Maps the saved subtitles to sorted half-open frame records. The frame
    /// projection reuses `FrameClockSync.segmentFrameRange` so the persisted ranges
    /// are identical to the ones the timeline cache derives.
    nonisolated static func timelineSubtitleFrameRecords(
        from subtitles: [SubtitleSegment],
        fps: Double
    ) -> [TimelineFrameSidecarStore.SubtitleFrameRecord] {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        return subtitles.map { segment in
            let startFrame = SubtitleTimeEditing.signedFrame(
                for: segment.start,
                fps: normalizedFPS
            )
            let endFrame = max(
                startFrame + 1,
                SubtitleTimeEditing.signedFrame(
                    for: segment.end,
                    fps: normalizedFPS
                )
            )
            return TimelineFrameSidecarStore.SubtitleFrameRecord(
                id: segment.id.uuidString,
                index: segment.index,
                startFrame: startFrame,
                endFrame: endFrame,
                text: segment.text,
                speaker: segment.speaker,
                isGap: segment.isGap,
                source: segment.source,
                speakerLineAssignments: segment.speakerLineAssignments,
                speakerAvatarLinePerformances: segment.speakerAvatarLinePerformances
            )
        }
    }

    /// Maps the timeline clips (already frame-native) to clip frame records,
    /// preserving the per-instance lineage and real source-media length.
    nonisolated static func timelineClipFrameRecords(
        from clips: [AISSProjectMappedClip]
    ) -> [TimelineFrameSidecarStore.ClipFrameRecord] {
        clips.map { clip in
            let rate = FrameTimeQuantizer.rate(for: clip.fps)
            return TimelineFrameSidecarStore.ClipFrameRecord(
                id: clip.id,
                trackID: clip.timelineTrackID,
                trackType: clip.timelineTrackType,
                trackOrder: clip.timelineTrackOrder,
                order: clip.order,
                kind: clip.kind.rawValue,
                sourceInstanceID: clip.sourceInstanceID,
                sourceRef: clip.sourceURL?.absoluteString,
                displayName: clip.displayName,
                timelineStartFrame: clip.timelineStartFrame,
                timelineEndFrame: clip.timelineEndFrame,
                sourceStartFrame: clip.sourceStartFrame,
                sourceEndFrame: clip.sourceEndFrame,
                sourceMediaFrameCount: clip.sourceMediaFrameCount,
                sourceFPS: TimelineFrameSidecarStore.RationalRate(
                    numerator: Int(rate.numerator),
                    denominator: Int(rate.denominator)
                ),
                sourceWidth: Int((clip.sourceSize?.width ?? 0).rounded()),
                sourceHeight: Int((clip.sourceSize?.height ?? 0).rounded())
            )
        }
    }

    /// Exports the timeline subtitle + clip frame sidecars into the project assets
    /// at the next monotonic generation, bound to the exact canonical FCPXML + SRT
    /// bytes just written. No-op when there is nothing durable to persist or the
    /// canonical documents are unreadable.
    func saveProjectTimelineFrameSidecarsIfPossible(
        result: TaptionFCPXMLProjectSaveResult,
        savedSubtitles: [SubtitleSegment],
        fps: Double
    ) {
        let clips = nleTimelineClips
        guard !savedSubtitles.isEmpty || !clips.isEmpty else {
            logAutomation(
                "project_timeline_frame_sidecar_save_skipped",
                fields: [
                    "project": .string(result.projectURL.lastPathComponent),
                    "status": .string("empty_timeline")
                ]
            )
            return
        }
        guard let fcpxmlData = try? Data(contentsOf: result.projectURL),
              let srtData = try? Data(contentsOf: result.srtSidecarURL) else {
            logAutomation(
                "project_timeline_frame_sidecar_save_skipped",
                fields: [
                    "project": .string(result.projectURL.lastPathComponent),
                    "status": .string("canonical_unreadable")
                ]
            )
            return
        }

        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let rate = FrameTimeQuantizer.rate(for: normalizedFPS)
        let subtitleRecords = Self.timelineSubtitleFrameRecords(from: savedSubtitles, fps: normalizedFPS)
        let clipRecords = Self.timelineClipFrameRecords(from: clips)
        let totalFrames = max(
            max(videoState.totalFrames, nleTimelineTotalFrames),
            FrameClockSync.maxUpperFrame(for: savedSubtitles, fps: normalizedFPS)
        )
        let generation = TimelineFrameSidecarStore.nextSaveGeneration(projectURL: result.projectURL)
        let saved = TimelineFrameSidecarStore.save(
            subtitleRecords: subtitleRecords,
            clipRecords: clipRecords,
            timelineFillerState: timelineFillerState,
            fps: TimelineFrameSidecarStore.RationalRate(
                numerator: Int(rate.numerator),
                denominator: Int(rate.denominator)
            ),
            totalFrames: totalFrames,
            canonicalFCPXMLData: fcpxmlData,
            canonicalSRTData: srtData,
            saveGeneration: generation,
            projectIdentity: result.projectURL.lastPathComponent,
            projectURL: result.projectURL
        )
        logAutomation(
            "project_timeline_frame_sidecar_saved",
            fields: [
                "saved": .bool(saved),
                "project": .string(result.projectURL.lastPathComponent),
                "save_generation": .int(generation),
                "subtitle_record_count": .int(subtitleRecords.count),
                "clip_record_count": .int(clipRecords.count),
                "total_frames": .int(totalFrames),
                "fps_num": .int(Int(rate.numerator)),
                "fps_den": .int(Int(rate.denominator)),
                "status": .string(saved ? "ok" : "invalid_or_write_failed")
            ]
        )
    }

    /// Restores the frame sidecars (if valid) and prewarms the existing indexes.
    /// Returns `false` — leaving the normal recompute prewarm to run — when no
    /// project bundle exists, the canonical documents are unreadable, or the
    /// bundle is missing / stale / corrupt / cross-generation (fail-closed), or
    /// does not line up with the freshly parsed canonical arrays (no partial
    /// trust). The canonical FCPXML/SRT stay the authority for the arrays; the
    /// sidecar only accelerates and validates the frame geometry.
    @discardableResult
    func hydrateProjectTimelineFrameSidecarsIfPossible(
        url: URL,
        canonicalSubtitles: [SubtitleSegment],
        canonicalClips: [AISSProjectMappedClip],
        expectedFillerState: TaptionTimelineFillerState = .empty,
        fps: Double
    ) -> Bool {
        guard let fcpxmlData = try? Data(contentsOf: url) else { return false }
        let srtURL = TaptionFCPXMLProjectWriter.srtSidecarURL(for: url)
        let srtData = (try? Data(contentsOf: srtURL)) ?? Data()

        let outcome = TimelineFrameSidecarStore.restore(
            projectURL: url,
            expectedProjectIdentity: url.lastPathComponent,
            canonicalFCPXMLData: fcpxmlData,
            canonicalSRTData: srtData
        )
        switch outcome {
        case .miss(let reason):
            // A project saved before atomic E has no manifest — the common case,
            // not a fault. Only an actual mismatch/corruption is logged.
            if reason != "manifest_missing" {
                logAutomation(
                    "project_timeline_frame_sidecar_fallback",
                    fields: [
                        "project": .string(url.lastPathComponent),
                        "reason": .string(reason),
                        "status": .string("recompute_fallback")
                    ]
                )
            }
            return false
        case .restored(let hydrated):
            let normalizedFPS = FrameClockSync.normalizeFPS(fps)
            guard Self.timelineFrameSidecarLinesUpWithCanonical(
                hydrated: hydrated,
                canonicalSubtitles: canonicalSubtitles,
                canonicalClips: canonicalClips,
                expectedFillerState: expectedFillerState,
                fps: normalizedFPS
            ) else {
                logAutomation(
                    "project_timeline_frame_sidecar_fallback",
                    fields: [
                        "project": .string(url.lastPathComponent),
                        "reason": .string("canonical_pairing_mismatch"),
                        "subtitle_record_count": .int(hydrated.subtitles.count),
                        "canonical_subtitle_count": .int(canonicalSubtitles.count),
                        "clip_record_count": .int(hydrated.clips.count),
                        "canonical_clip_count": .int(canonicalClips.count),
                        "status": .string("recompute_fallback")
                    ]
                )
                return false
            }
            // Eagerly install the existing synced-clip index from the validated
            // frames (matching the >1 guard used by the lazy build path), so the
            // first playhead sync does not rebuild it.
            if canonicalClips.count > 1 {
                nleSyncedClipIndex = NLEMulticlipTimelinePlanner.SyncedClipIndex(clips: canonicalClips)
            }
            let hydratedSubtitles = TimelineFrameSidecarIndexBuilder.subtitleSegments(
                from: hydrated.subtitles,
                fps: normalizedFPS
            )
            if hydratedSubtitles.contains(where: \.isGap),
               subtitles != hydratedSubtitles {
                subtitles = hydratedSubtitles
                // The sidecar is the just-opened project's saved native state,
                // not a user edit. Include its persisted silence rows in the
                // save baseline so a slow-path reopen cannot start dirty.
                resetSubtitleSaveBaseline()
            }
            logAutomation(
                "project_timeline_frame_sidecar_hydrated",
                fields: [
                    "project": .string(url.lastPathComponent),
                    "save_generation": .int(hydrated.manifest.saveGeneration),
                    "subtitle_record_count": .int(hydrated.subtitles.count),
                    "clip_record_count": .int(hydrated.clips.count),
                    "clip_index_prewarmed": .bool(canonicalClips.count > 1),
                    "total_frames": .int(hydrated.manifest.totalFrames),
                    "status": .string("ok")
                ]
            )
            return true
        }
    }

    /// Defensive "no partial trust" cross-check: the freshly parsed canonical
    /// arrays must match the persisted frame geometry in count and (positionally,
    /// after sorting) frame ranges. The canonical hash match already guarantees
    /// identical documents; this guards against parser nondeterminism or an
    /// on-open overlap repair shifting the frames.
    nonisolated static func timelineFrameSidecarLinesUpWithCanonical(
        hydrated: AISSProjectTimelineFrameSidecarStore.Hydrated,
        canonicalSubtitles: [SubtitleSegment],
        canonicalClips: [AISSProjectMappedClip],
        expectedFillerState: TaptionTimelineFillerState = .empty,
        fps: Double
    ) -> Bool {
        let hydratedRealSubtitles = hydrated.subtitles.filter { !$0.isGap }
        let canonicalRealSubtitles = canonicalSubtitles.filter { !$0.isGap }
        guard hydratedRealSubtitles.count == canonicalRealSubtitles.count,
              (hydrated.manifest.timelineFillerState ?? .empty) == expectedFillerState,
              hydrated.clips.count == canonicalClips.count else {
            return false
        }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let canonicalSubtitleRanges = canonicalRealSubtitles
            .map { FrameClockSync.segmentFrameRange(for: $0, fps: normalizedFPS) }
            .sorted { lhs, rhs in
                lhs.lowerBound != rhs.lowerBound
                    ? lhs.lowerBound < rhs.lowerBound
                    : lhs.upperBound < rhs.upperBound
            }
        let hydratedRealRecords = hydratedRealSubtitles.sorted { lhs, rhs in
            lhs.startFrame != rhs.startFrame
                ? lhs.startFrame < rhs.startFrame
                : lhs.endFrame < rhs.endFrame
        }
        for (record, range) in zip(hydratedRealRecords, canonicalSubtitleRanges)
        where record.startFrame != range.lowerBound || record.endFrame != range.upperBound {
            return false
        }

        let canonicalClipWindows = canonicalClips
            .map { ($0.timelineStartFrame, $0.timelineEndFrame) }
            .sorted { lhs, rhs in lhs.0 != rhs.0 ? lhs.0 < rhs.0 : lhs.1 < rhs.1 }
        let recordClipWindows = hydrated.clips
            .map { ($0.timelineStartFrame, $0.timelineEndFrame) }
            .sorted { lhs, rhs in lhs.0 != rhs.0 ? lhs.0 < rhs.0 : lhs.1 < rhs.1 }
        for (window, canonical) in zip(recordClipWindows, canonicalClipWindows)
        where window.0 != canonical.0 || window.1 != canonical.1 {
            return false
        }
        return true
    }

    /// rev430 atomic E2: builds the FCPXML open plan from the validated frame
    /// sidecars with ZERO FCPXML/SRT semantic parsing — only the raw canonical
    /// bytes' size + SHA-256 authenticate the bundle. Hydrates the subtitle/clip
    /// arrays (with their stable UUIDs and per-clip lineage) directly from the
    /// persisted frame records, so the caller can install identical user-visible
    /// state without `FinalCutProjectImport.parse`/`reconstruct` or `SRTParser`.
    ///
    /// Fails closed (returns nil → canonical parse slow path) for every case the
    /// fast path cannot trust: unreadable canonical FCPXML, no validated Taption
    /// asset bundle (a foreign/legacy/third-party FCPXML or a stale/hash-broken
    /// `.assets` tree), or a missing / corrupt / cross-generation / hash-mismatched
    /// frame sidecar. The canonical FCPXML + SRT stay the sole hash authority: any
    /// external edit to either document invalidates the bundle and re-parses.
    nonisolated static func resolveValidatedFrameSidecarOpenPlan(
        url: URL
    ) -> ValidatedFrameSidecarOpenResolution {
        // Raw canonical bytes only — never a semantic parse on this path.
        guard let fcpxmlData = try? Data(contentsOf: url) else {
            return .declined(loggableReason: nil)
        }
        // Require the validated Taption asset bundle: it carries the trusted edit
        // environment / markers / styles / speech ranges the fast path installs.
        // A foreign FCPXML (no manifest → nil) or a stale/hash-broken tree (throws)
        // is not trusted, so the fast path declines and the slow path degrades it.
        guard let assetState = try? TaptionFCPXMLProjectAssetsReader.validatedState(for: url) else {
            return .declined(loggableReason: nil)
        }
        let projectUserSettings = try? TaptionFCPXMLProjectAssetsReader
            .validatedProjectUserSettings(for: url)
        let recognitionBaseline = try? TaptionFCPXMLProjectAssetsReader
            .validatedRecognitionBaseline(for: url)

        let srtURL = TaptionFCPXMLProjectWriter.srtSidecarURL(for: url)
        let srtData = (try? Data(contentsOf: srtURL)) ?? Data()

        let outcome = TimelineFrameSidecarStore.restore(
            projectURL: url,
            expectedProjectIdentity: url.lastPathComponent,
            canonicalFCPXMLData: fcpxmlData,
            canonicalSRTData: srtData
        )
        guard case .restored(let hydrated) = outcome else {
            let reason: String? = if case .miss(let reason) = outcome,
                                     reason != "manifest_missing" {
                reason
            } else {
                nil
            }
            return .declined(loggableReason: reason)
        }

        // Hydrate the frame-native arrays directly. `normalizeFPS` maps the stored
        // rational fps back to the same canonical rate the parse path would derive,
        // so every frame→seconds projection below matches the slow path exactly.
        let fps = FrameClockSync.normalizeFPS(hydrated.manifest.fps.framesPerSecond)
        guard (hydrated.manifest.timelineFillerState ?? .empty)
            == assetState.timelineFillerState else {
            return .declined(loggableReason: "timeline_filler_state_mismatch")
        }
        let clips = TimelineFrameSidecarIndexBuilder.clips(from: hydrated.clips)
        let subtitles = TimelineFrameSidecarIndexBuilder.subtitleSegments(
            from: hydrated.subtitles,
            fps: fps
        )
        let totalFrames = max(
            0,
            assetState.timelineFillerState.totalFrames,
            clips.map(\.timelineEndFrame).max()
                ?? hydrated.manifest.totalFrames
        )
        let preparedCache = ContentViewModel.buildTimelineCache(
            sourceSubtitles: subtitles,
            signature: TimelineCacheSignature(
                sourceFingerprint: 0,
                fpsMilliframe: Int((fps * 1_000).rounded()),
                totalFrames: max(1, totalFrames)
            ),
            normalizedFPS: fps,
            rawCanvasTotalFrames: totalFrames,
            quantizationCorrectionFPS: totalFrames > 0 ? fps : nil
        )
        let preparedPresentation = PreparedProjectOpenTimelinePresentation(
            cache: preparedCache,
            snapshot: TimelineSnapshot.build(
                documentVersion: 1,
                subtitles: preparedCache.timelineSubtitles,
                clips: [],
                totalFrames: preparedCache.timelineTotalFrames,
                fps: fps
            )
        )
        return .opened(
            plan: FCPXMLProjectOpenPlan(
                url: url,
                fps: fps,
                clips: clips,
                importedSubtitles: subtitles,
                clipTransitions: assetState.clipTransitions,
                unsupportedTransitionLocations: [],
                subtitleSource: "canonical_frame_sidecar",
                assetState: assetState,
                projectUserSettings: projectUserSettings,
                projectAssetStateWasReset: false,
                persistsSourceProject: true,
                isFastPath: true,
                recognitionBaseline: recognitionBaseline,
                preparedTimelinePresentation: preparedPresentation
            ),
            diagnostics: ValidatedFrameSidecarOpenDiagnostics(
                saveGeneration: hydrated.manifest.saveGeneration,
                subtitleRecordCount: hydrated.subtitles.count,
                clipRecordCount: hydrated.clips.count,
                totalFrames: hydrated.manifest.totalFrames
            )
        )
    }

    func recordValidatedFrameSidecarOpenResolution(
        _ resolution: ValidatedFrameSidecarOpenResolution,
        url: URL
    ) -> FCPXMLProjectOpenPlan? {
        switch resolution {
        case .opened(let plan, let diagnostics):
            logAutomation(
                "project_timeline_frame_sidecar_fast_path",
                fields: [
                    "project": .string(url.lastPathComponent),
                    "save_generation": .int(diagnostics.saveGeneration),
                    "subtitle_record_count": .int(diagnostics.subtitleRecordCount),
                    "clip_record_count": .int(diagnostics.clipRecordCount),
                    "total_frames": .int(diagnostics.totalFrames),
                    "status": .string("hydrated")
                ]
            )
            return plan
        case .declined(let loggableReason):
            if let loggableReason {
                logAutomation(
                    "project_timeline_frame_sidecar_fast_path_fallback",
                    fields: [
                        "project": .string(url.lastPathComponent),
                        "reason": .string(loggableReason),
                        "status": .string("canonical_parse_fallback")
                    ]
                )
            }
            return nil
        }
    }

    func makeValidatedFrameSidecarOpenPlan(url: URL) -> FCPXMLProjectOpenPlan? {
        recordValidatedFrameSidecarOpenResolution(
            Self.resolveValidatedFrameSidecarOpenPlan(url: url),
            url: url
        )
    }
}
