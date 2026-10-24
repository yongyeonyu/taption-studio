import Foundation
import TaptionCoreEngine
import FinalierProjectFormatKit

extension ContentViewModel {
    /// The fully resolved inputs for installing a project into the editor,
    /// produced by EITHER the `.finalier` open (`resolveFinalierOpenPlan`: head
    /// generation, zero FCPXML/SRT parsing) OR a third-party Final Cut /
    /// LumaFusion import (`persistsSourceProject == false`).
    /// `applyOpenedFCPXMLProject` installs identical user-visible state from either.
    nonisolated struct FCPXMLProjectOpenPlan: Sendable {
        let url: URL
        let fps: Double
        let clips: [AISSProjectMappedClip]
        /// Import path: freshly parsed subtitles to normalize. Package path: the
        /// final, overlap-repaired, stable-id subtitles hydrated from the generation.
        let importedSubtitles: [SubtitleSegment]
        let clipTransitions: [NLEClipTransition]
        let unsupportedTransitionLocations: [Int]
        let subtitleSource: String
        let assetState: TaptionFCPXMLProjectAssetState?
        let projectUserSettings: TaptionProjectUserSettingsAsset?
        let projectAssetStateWasReset: Bool
        /// False for third-party imports that must become an unsaved Taption
        /// session rather than treating the selected source file as writable.
        let persistsSourceProject: Bool
        /// True only for a package open: skips import normalization + overlap
        /// repair (the generation is already the final truth).
        let isFastPath: Bool
        var recognitionBaseline: WordCorrectionRecognitionBaseline? = nil
        var preparedTimelinePresentation:
            PreparedProjectOpenTimelinePresentation? = nil
        var speechTimelineAnalysis: SpeechTimelineAnalysis? = nil
        /// The package generation this plan was hydrated from (derived caches bind to it).
        var generationID: UUID? = nil
    }

    nonisolated struct PreparedProjectOpenTimelinePresentation: Sendable {
        let cache: TimelineCache
        let snapshot: TimelineSnapshot
    }

    nonisolated struct ValidatedFrameSidecarOpenDiagnostics: Sendable {
        let generationSequence: Int
        let generationID: UUID
        let subtitleRecordCount: Int
        let clipRecordCount: Int
        let totalFrames: Int
        let conflictHeads: [TaptionFinalierGeneration]
        let quarantinedCount: Int
        let unresolvedMediaCount: Int
        /// The unresolved records themselves, for the Relink sheet.
        var unresolvedMedia: [FinalierUnresolvedMedia] = []
    }

    nonisolated enum ValidatedFrameSidecarOpenResolution: Sendable {
        case opened(
            plan: FCPXMLProjectOpenPlan,
            diagnostics: ValidatedFrameSidecarOpenDiagnostics
        )
        case failed(FinalierOpenFailure)
    }

    /// Opens a `.finalier` project: the highest valid generation, quarantine
    /// fallback for a damaged newer one, and a surfaced sibling head. Media that
    /// no longer resolves degrades to a timeline + subtitles view without the
    /// video (relink is a separate flow).
    @discardableResult
    func loadFinalierProject(from url: URL) -> Bool {
        projectOpenLoadSession.cancel()
        let openStartedUptime = ProcessInfo.processInfo.systemUptime
        let projectOpenTraceContext = currentProjectOpenTraceContext()
        scheduleProjectOpenMainActorResponsivenessProbe(
            source: "finalier_project_open",
            scheduledUptime: openStartedUptime,
            context: projectOpenTraceContext
        )
        var phaseStartedUptime = openStartedUptime
        let resolution = Self.resolveFinalierOpenPlan(url: url)
        phaseStartedUptime = logProjectOpenMainActorPhase(
            "finalier_generation_plan",
            source: "finalier_project_open",
            phaseStartedUptime: phaseStartedUptime,
            openStartedUptime: openStartedUptime,
            context: projectOpenTraceContext,
            fields: ["fast_path": .bool(true)]
        )
        guard let resolved = recordFinalierOpenResolution(resolution, url: url) else {
            return false
        }
        applyResolvedFinalierOpen(resolved, url: url)
        _ = logProjectOpenMainActorPhase(
            "project_apply_returned",
            source: "finalier_project_open",
            phaseStartedUptime: phaseStartedUptime,
            openStartedUptime: openStartedUptime,
            context: projectOpenTraceContext,
            fields: ["fast_path": .bool(true)]
        )
        return true
    }

    /// Installs a resolved package plan and surfaces its notices once.
    func applyResolvedFinalierOpen(
        _ resolved: (plan: FCPXMLProjectOpenPlan, diagnostics: ValidatedFrameSidecarOpenDiagnostics),
        url: URL
    ) {
        flushAutosaveBackupIfNeeded(
            reason: SubtitleAutosaveTrigger.importReplace.rawValue
        )
        applyOpenedFCPXMLProject(resolved.plan)
        presentFinalierOpenNotices(resolved.diagnostics, url: url)
    }

    /// Imports a third-party Final Cut Pro FCPXML as a NEW unsaved FINALiER
    /// session. The selected file is never treated as a writable project; the
    /// first Save creates a `.finalier` package. (Native FCPXML open was removed:
    /// `.finalier` is the only project truth.)
    @discardableResult
    func loadFCPXMLProject(from url: URL) -> Bool {
        projectOpenLoadSession.cancel()
        let openStartedUptime = ProcessInfo.processInfo.systemUptime
        let projectOpenTraceContext = currentProjectOpenTraceContext()
        scheduleProjectOpenMainActorResponsivenessProbe(
            source: "fcpxml_project_open",
            scheduledUptime: openStartedUptime,
            context: projectOpenTraceContext
        )
        var phaseStartedUptime = openStartedUptime
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }
#if DEBUG
        fcpxmlOpenParseInvocations = 0
        fcpxmlOpenReconstructInvocations = 0
#endif

        let xml: String
        do {
            xml = try String(contentsOf: url, encoding: .utf8)
        } catch {
            statusMessage = AppUIStrings.projectLoadFailed(error.localizedDescription)
            logAutomation(
                "fcpxml_project_load_failed",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "status": .string("error"),
                    "reason": .string("unreadable")
                ]
            )
            return false
        }
        phaseStartedUptime = logProjectOpenMainActorPhase(
            "import_fcpxml_read",
            source: "fcpxml_project_open",
            phaseStartedUptime: phaseStartedUptime,
            openStartedUptime: openStartedUptime,
            context: projectOpenTraceContext,
            fields: ["byte_count": .int(xml.utf8.count)]
        )

        let parsed = FinalCutProjectImport.parse(xml)
#if DEBUG
        fcpxmlOpenParseInvocations += 1
#endif
        guard Self.isSupportedProjectImport(parsed, xml: xml) else {
            statusMessage = AppUIStrings.projectImportUnsupportedMessage
            logAutomation(
                "fcpxml_project_load_failed",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "status": .string("unsupported"),
                    "reason": .string("invalid_or_unsupported_structure")
                ]
            )
            return false
        }
        flushAutosaveBackupIfNeeded(
            reason: SubtitleAutosaveTrigger.importReplace.rawValue
        )
        let reconstructed = FinalCutProjectImport.reconstruct(parsed)
#if DEBUG
        fcpxmlOpenReconstructInvocations += 1
#endif
        phaseStartedUptime = logProjectOpenMainActorPhase(
            "import_timeline_reconstruct",
            source: "fcpxml_project_open",
            phaseStartedUptime: phaseStartedUptime,
            openStartedUptime: openStartedUptime,
            context: projectOpenTraceContext,
            fields: [
                "clip_count": .int(reconstructed.clips.count),
                "segment_count": .int(reconstructed.subtitles.count)
            ]
        )
        applyOpenedFCPXMLProject(
            FCPXMLProjectOpenPlan(
                url: url,
                fps: FrameClockSync.normalizeFPS(parsed.fps),
                clips: reconstructed.clips,
                importedSubtitles: reconstructed.subtitles,
                clipTransitions: reconstructed.transitions,
                unsupportedTransitionLocations: reconstructed.unsupportedTransitionLocations,
                subtitleSource: "fcpxml_titles",
                assetState: nil,
                projectUserSettings: nil,
                projectAssetStateWasReset: false,
                persistsSourceProject: false,
                isFastPath: false
            )
        )
        _ = logProjectOpenMainActorPhase(
            "project_apply_returned",
            source: "fcpxml_project_open",
            phaseStartedUptime: phaseStartedUptime,
            openStartedUptime: openStartedUptime,
            context: projectOpenTraceContext,
            fields: ["fast_path": .bool(false)]
        )
        return true
    }

    /// The import adapter requires one positive-duration video spine and
    /// resolvable asset references. Fail before replacing any editor state when
    /// a foreign/partial XML does not meet that contract.
    nonisolated static func isSupportedProjectImport(
        _ parsed: FinalCutProjectImport.ParsedProject,
        xml: String
    ) -> Bool {
        guard xml.localizedCaseInsensitiveContains("<fcpxml"),
              !parsed.clips.isEmpty else {
            return false
        }
        return parsed.clips.allSatisfy { clip in
            clip.durationFrame > 0
                && !clip.assetRef.isEmpty
                && parsed.assetSources[clip.assetRef]?.isEmpty == false
        }
    }
}

/// A sibling head that another device saved from the same parent. Surfaced once
/// with "Open Other Version as Copy"; nothing is merged or pruned silently.
nonisolated struct FinalierConflictPrompt: Equatable, Sendable {
    let packageURL: URL
    let conflictGeneration: TaptionFinalierGeneration
    let conflictCount: Int
}
