import FinalierPackageIO
import FinalierProjectFormatKit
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
                sourceInstanceID: record.sourceInstanceID,
                isDeleted: record.isDeleted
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
    /// projection reuses `SubtitleTimeEditing.signedFrame` so the persisted ranges
    /// are identical to the ones the timeline cache derives.
    nonisolated static func timelineSubtitleFrameRecords(
        from subtitles: [SubtitleSegment],
        fps: Double
    ) -> [TimelineFrameSidecarStore.SubtitleFrameRecord] {
        FinalierTimelineRecordBuilder.subtitleRecords(from: subtitles, fps: fps)
    }

    /// Maps the timeline clips (already frame-native) to clip frame records,
    /// preserving the per-instance lineage and real source-media length. The
    /// source reference is the absolute URL string; a package stores a
    /// `media.json` id there instead (`FinalierDocumentMapper`).
    nonisolated static func timelineClipFrameRecords(
        from clips: [AISSProjectMappedClip]
    ) -> [TimelineFrameSidecarStore.ClipFrameRecord] {
        FinalierTimelineRecordBuilder.clipRecords(from: clips) { $0.sourceURL?.absoluteString }
    }

    /// Opens a `.finalier` package off the main actor and builds the exact open
    /// plan: the head generation's frame records hydrate subtitles, clips, stable
    /// ids and per-clip lineage with ZERO FCPXML/SRT parsing (those formats are
    /// export derivatives only). Every failure is classified, never swallowed.
    nonisolated static func resolveFinalierOpenPlan(
        url: URL
    ) -> ValidatedFrameSidecarOpenResolution {
        let opened: FinalierOpenedProject
        do {
            opened = try FinalierProjectStore.open(url: url)
        } catch {
            return .failed(FinalierOpenFailure(error))
        }
        let decoded = opened.decoded
        let fps = FrameClockSync.normalizeFPS(decoded.timeline.fps.framesPerSecond)
        let clipRecords = decoded.timeline.clips.map { record in
            record.replacingSourceRef(
                record.sourceRef.map { opened.mediaURLByID[$0.lowercased()]?.absoluteString ?? $0 }
            )
        }
        let assetState = FinalierDocumentMapper.assetState(
            from: decoded,
            subtitleTypingEffect: opened.subtitleTypingEffect,
            subtitleEmphasis: opened.subtitleEmphasis,
            decorDocument: opened.decorDocument
        )
        let clips = TimelineFrameSidecarIndexBuilder.clips(from: clipRecords)
        let subtitles = TimelineFrameSidecarIndexBuilder.subtitleSegments(
            from: decoded.subtitles.records,
            fps: fps
        )
        let totalFrames = max(
            0,
            assetState.timelineFillerState.totalFrames,
            clips.map(\.timelineEndFrame).max() ?? decoded.timeline.totalFrames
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
                subtitleSource: "finalier_generation",
                assetState: assetState,
                projectUserSettings: decoded.settings.userSettings,
                projectAssetStateWasReset: false,
                persistsSourceProject: true,
                isFastPath: true,
                recognitionBaseline: opened.recognitionBaseline,
                preparedTimelinePresentation: preparedPresentation,
                speechTimelineAnalysis: opened.speechTimelineAnalysis,
                generationID: opened.generation.generationID
            ),
            diagnostics: ValidatedFrameSidecarOpenDiagnostics(
                generationSequence: opened.generation.sequence,
                generationID: opened.generation.generationID,
                subtitleRecordCount: decoded.subtitles.records.count,
                clipRecordCount: decoded.timeline.clips.count,
                totalFrames: decoded.timeline.totalFrames,
                conflictHeads: opened.conflictHeads,
                quarantinedCount: opened.quarantined.count,
                unresolvedMediaCount: opened.unresolvedMediaIDs.count,
                unresolvedMedia: decoded.mediaCatalog.records
                    .filter { opened.unresolvedMediaIDs.contains($0.mediaID.uuidString.lowercased()) }
                    .map(FinalierUnresolvedMedia.init(record:))
            )
        )
    }

    /// Logs the resolution and returns the plan, or reports a classified failure.
    func recordFinalierOpenResolution(
        _ resolution: ValidatedFrameSidecarOpenResolution,
        url: URL
    ) -> (plan: FCPXMLProjectOpenPlan, diagnostics: ValidatedFrameSidecarOpenDiagnostics)? {
        switch resolution {
        case .opened(let plan, let diagnostics):
            FinalierAnalytics.feature("project", "open", result: .ok, [
                "value_bucket": FinalierAnalytics.countBucket(diagnostics.clipRecordCount)
            ])
            logAutomation(
                "finalier_project_open_resolved",
                fields: [
                    "project": .string(url.lastPathComponent),
                    "generation_sequence": .int(diagnostics.generationSequence),
                    "subtitle_record_count": .int(diagnostics.subtitleRecordCount),
                    "clip_record_count": .int(diagnostics.clipRecordCount),
                    "total_frames": .int(diagnostics.totalFrames),
                    "conflict_head_count": .int(diagnostics.conflictHeads.count),
                    "quarantined_count": .int(diagnostics.quarantinedCount),
                    "unresolved_media_count": .int(diagnostics.unresolvedMediaCount),
                    "status": .string("hydrated")
                ]
            )
            return (plan, diagnostics)
        case .failed(let failure):
            FinalierAnalytics.feature("project", "open", result: .fail)
            statusMessage = AppUIStrings.finalierOpenFailureMessage(failure)
            logAutomation(
                "finalier_project_open_failed",
                fields: [
                    "project": .string(url.lastPathComponent),
                    "failure": .string(String(describing: failure)),
                    "status": .string("error")
                ]
            )
            return nil
        }
    }

    /// Surfaces what the open found beside the project itself: a sibling head
    /// (two devices saved from one parent) is offered once as "open as copy",
    /// quarantined generations are reported once.
    func presentFinalierOpenNotices(
        _ diagnostics: ValidatedFrameSidecarOpenDiagnostics,
        url: URL
    ) {
        if let other = diagnostics.conflictHeads.first {
            finalierConflictPrompt = FinalierConflictPrompt(
                packageURL: url,
                conflictGeneration: other,
                conflictCount: diagnostics.conflictHeads.count
            )
        }
        if diagnostics.quarantinedCount > 0 {
            statusMessage = AppUIStrings.finalierQuarantinedMessage
        } else if diagnostics.unresolvedMediaCount > 0 {
            statusMessage = AppUIStrings.finalierMediaNeedsRelinkMessage
        }
        // Relink state is published here, before the open callback returns.
        presentFinalierMediaRelink(diagnostics.unresolvedMedia, packageURL: url)
    }
}

extension ContentViewModel {
    /// Open In / Files entry for a `.finalier` package: same load path as the
    /// project browser, with the selected item's security scope held for the
    /// duration of the open.
    func openFinalierProjectFromExternalURL(_ url: URL) {
        guard !deferSessionReplacementUntilSaved(
            source: "finalier_external_open",
            replay: { [weak self] in self?.openFinalierProjectFromExternalURL(url) }
        ) else { return }
        requestCancelWhisperMenuModelPrewarm(reason: "project_open")
        let didAccess = url.startAccessingSecurityScopedResource()
        isProjectBrowserPresented = false
        // A Files/iCloud package is read off the main actor; the scope is held
        // until the open finished or was replaced.
        loadFinalierProjectOffMain(from: url, source: "finalier_external_open") { [weak self] outcome in
            if didAccess { url.stopAccessingSecurityScopedResource() }
            if outcome == .failed, let self {
                self.projectImportErrorMessage = self.statusMessage
            }
        }
    }

    /// Materializes the sibling head named by the conflict prompt as an
    /// independent managed package (new `projectID`) and opens it. The current
    /// project stays untouched on disk.
    func openFinalierConflictVersionAsCopy() {
        guard finalierConflictPrompt != nil else { return }
        guard !deferSessionReplacementUntilSaved(
            source: "finalier_conflict_copy_open",
            replay: { [weak self] in self?.openFinalierConflictVersionAsCopy() }
        ) else { return }
        guard let prompt = finalierConflictPrompt else { return }
        finalierConflictPrompt = nil
        let stem = prompt.packageURL.deletingPathExtension().lastPathComponent
        let destination = localProjectStore.newFinalierProjectURL(projectName: "\(stem) copy")
        let sourceURL = prompt.packageURL
        let generation = prompt.conflictGeneration
        // The copy carries the package's managed media, so it runs with the
        // open off the main actor.
        loadFinalierProjectOffMain(
            from: destination,
            source: "finalier_conflict_copy_open",
            prepare: { destination in
                try FinalierProjectStore.copyPackage(
                    from: sourceURL,
                    generation: generation,
                    to: destination
                )
            },
            prepareFailed: { [weak self] error in
                guard let self else { return }
                self.statusMessage = AppUIStrings.finalierConflictCopyFailed(error.localizedDescription)
                self.projectImportErrorMessage = self.statusMessage
            }
        )
    }
}
