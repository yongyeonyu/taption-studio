import Foundation
import TaptionCoreEngine

extension ContentViewModel {
    /// The fully resolved inputs for opening a Taption-authored FCPXML project,
    /// produced by EITHER the rev430 atomic E2 validated-frame-sidecar fast path
    /// (zero FCPXML/SRT parsing) or the canonical parse/reconstruct slow path.
    /// `applyOpenedFCPXMLProject` installs identical user-visible state from either.
    nonisolated struct FCPXMLProjectOpenPlan: Sendable {
        let url: URL
        let fps: Double
        let clips: [AISSProjectMappedClip]
        /// Slow path: freshly parsed subtitles to normalize. Fast path: the final,
        /// overlap-repaired, stable-id subtitles hydrated straight from the sidecar.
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
        /// True only for the pre-parse sidecar fast path: skips import
        /// normalization + overlap repair (the sidecar is already the final truth).
        let isFastPath: Bool
        var recognitionBaseline: WordCorrectionRecognitionBaseline? = nil
        var preparedTimelinePresentation:
            PreparedProjectOpenTimelinePresentation? = nil
    }

    nonisolated struct PreparedProjectOpenTimelinePresentation: Sendable {
        let cache: TimelineCache
        let snapshot: TimelineSnapshot
    }

    nonisolated struct ValidatedFrameSidecarOpenDiagnostics: Sendable {
        let saveGeneration: Int
        let subtitleRecordCount: Int
        let clipRecordCount: Int
        let totalFrames: Int
    }

    nonisolated enum ValidatedFrameSidecarOpenResolution: Sendable {
        case opened(
            plan: FCPXMLProjectOpenPlan,
            diagnostics: ValidatedFrameSidecarOpenDiagnostics
        )
        case declined(loggableReason: String?)
    }

    /// Opens a Taption-authored FCPXML as a project — the native FCPXML open
    /// path (ACTION_ITEMS item#2). Parses the spine + titles back into the
    /// in-app clip/subtitle model (`FinalCutProjectImport.parse`/`reconstruct`,
    /// device-free verified) and installs it through the same multiclip timeline
    /// path `.aissproj` uses, so clips, per-clip trims, cut boundaries, and
    /// subtitles reconstruct in-app.
    ///
    /// Same-device same-path media loads for playback via the NLE composition;
    /// a missing/moved source degrades to a timeline + subtitles view without
    /// the video (no crash). Reconnecting moved media (prompt for the original)
    /// is a follow-up gated on the owner's policy decision.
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
        phaseStartedUptime = logProjectOpenMainActorPhase(
            "autosave_flush_and_security_scope",
            source: "fcpxml_project_open",
            phaseStartedUptime: phaseStartedUptime,
            openStartedUptime: openStartedUptime,
            context: projectOpenTraceContext
        )
#if DEBUG
        fcpxmlOpenParseInvocations = 0
        fcpxmlOpenReconstructInvocations = 0
        fcpxmlOpenSRTParseInvocations = 0
#endif

        // rev430 atomic E2: pre-parse validated-frame-sidecar fast path. Reads only
        // the raw FCPXML/SRT bytes (size + SHA-256) to authenticate the bundle, then
        // hydrates the subtitle/clip arrays, stable UUIDs and per-clip lineage
        // directly from the frame sidecars — ZERO `FinalCutProjectImport`
        // parse/reconstruct and ZERO `SRTParser` parsing. Any missing / stale /
        // corrupt / cross-generation / foreign / hash-mismatched bundle returns nil
        // and falls through to the canonical parse slow path below (fail-closed).
        if var fastPlan = makeValidatedFrameSidecarOpenPlan(url: url) {
            fastPlan.recognitionBaseline = try? TaptionFCPXMLProjectAssetsReader
                .validatedRecognitionBaseline(for: url)
            phaseStartedUptime = logProjectOpenMainActorPhase(
                "validated_frame_sidecar_plan",
                source: "fcpxml_project_open",
                phaseStartedUptime: phaseStartedUptime,
                openStartedUptime: openStartedUptime,
                context: projectOpenTraceContext,
                fields: [
                    "fast_path": .bool(true),
                    "clip_count": .int(fastPlan.clips.count),
                    "segment_count": .int(fastPlan.importedSubtitles.count)
                ]
            )
            flushAutosaveBackupIfNeeded(
                reason: SubtitleAutosaveTrigger.importReplace.rawValue
            )
            applyOpenedFCPXMLProject(fastPlan)
            _ = logProjectOpenMainActorPhase(
                "project_apply_returned",
                source: "fcpxml_project_open",
                phaseStartedUptime: phaseStartedUptime,
                openStartedUptime: openStartedUptime,
                context: projectOpenTraceContext,
                fields: ["fast_path": .bool(true)]
            )
            return true
        }
        phaseStartedUptime = logProjectOpenMainActorPhase(
            "validated_frame_sidecar_plan",
            source: "fcpxml_project_open",
            phaseStartedUptime: phaseStartedUptime,
            openStartedUptime: openStartedUptime,
            context: projectOpenTraceContext,
            fields: ["fast_path": .bool(false)]
        )

        // L-5: `try?` discarded the error and the filename was passed into the
        // `{reason}` slot every other caller fills with the failure text.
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
            "canonical_fcpxml_read",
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
        phaseStartedUptime = logProjectOpenMainActorPhase(
            "canonical_fcpxml_parse",
            source: "fcpxml_project_open",
            phaseStartedUptime: phaseStartedUptime,
            openStartedUptime: openStartedUptime,
            context: projectOpenTraceContext
        )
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

        // Taption-authored projects validate every `<name>.assets` hash before
        // using app-only state. A third-party standalone FCPXML has no manifest
        // and opens with reset app state. A present-but-stale asset tree used
        // to fail CLOSED here — one out-of-date hash bricked the project
        // forever (owner: "내 프로젝트 3" never opened again,
        // asset_validation_failed on v332/v333). Degrade instead: open from
        // the canonical FCPXML spine with reset app-only state, exactly like
        // a manifest-less import, and say so. The next full save rewrites the
        // manifest, so the project heals itself.
        // A save that was killed mid-flight leaves a mixed generation on disk:
        // some canonical files from the new save, some from the previous one.
        // Decide between finishing it and undoing it BEFORE the hash validation
        // below, so that validation sees one coherent generation instead of
        // reporting a mismatch that silently resets app-only state.
        //
        // One hook is enough. A mixed generation always fails the manifest hash
        // check, and the validated-frame-sidecar fast path above is fail-closed
        // on exactly that condition, so every entry point — direct open, recent
        // project, import — funnels into this function before it trusts the
        // asset tree. Hooks in the fast path or in the recent-project resolver
        // would be unreachable code.
        let saveRecovery: TaptionFCPXMLProjectSaveRecovery
        do {
            saveRecovery = try TaptionFCPXMLProjectSaveJournal.recoverIfNeeded(for: url)
        } catch {
            saveRecovery = .notNeeded
            logAutomation(
                "fcpxml_project_save_recovery",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "status": .string("failed"),
                    "error": .string(error.localizedDescription)
                ]
            )
        }
        switch saveRecovery {
        case .notNeeded:
            break
        case .forwardCommitted, .rolledBack:
            logAutomation(
                "fcpxml_project_save_recovery",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "status": .string(saveRecovery.automationStatus),
                    "generation": .string(saveRecovery.generationID ?? "")
                ]
            )
        }

        var assetState: TaptionFCPXMLProjectAssetState?
        var projectUserSettings: TaptionProjectUserSettingsAsset?
        var subtitleMetadata: SubtitleMetadataSidecar?
        var projectAssetStateWasReset = false
        do {
            assetState = try TaptionFCPXMLProjectAssetsReader.validatedState(for: url)
            projectUserSettings = assetState == nil
                ? nil
                : try TaptionFCPXMLProjectAssetsReader.validatedProjectUserSettings(for: url)
            subtitleMetadata = assetState == nil
                ? nil
                : try TaptionFCPXMLProjectAssetsReader.validatedSubtitleMetadata(for: url)
        } catch {
            assetState = nil
            projectUserSettings = nil
            subtitleMetadata = nil
            projectAssetStateWasReset = true
            logAutomation(
                "fcpxml_project_asset_state_reset",
                fields: [
                    "filename": .string(AutomationLogger.pathTail(url)),
                    "status": .string("degraded"),
                    "reason": .string("asset_validation_failed"),
                    "error": .string(error.localizedDescription)
                ]
            )
        }
        phaseStartedUptime = logProjectOpenMainActorPhase(
            "project_asset_validation",
            source: "fcpxml_project_open",
            phaseStartedUptime: phaseStartedUptime,
            openStartedUptime: openStartedUptime,
            context: projectOpenTraceContext,
            fields: [
                "asset_manifest_validated": .bool(assetState != nil),
                "asset_state_reset": .bool(projectAssetStateWasReset)
            ]
        )
        // Prefer the Taption sidecar's authoritative per-clip lineage (the exact
        // source-instance token and real media length) so a saved pure split
        // restores its shared lineage and full-length identity precisely — the
        // interoperable FCPXML spine carries neither. The per-clip source/timeline
        // geometry rides along so `reconstruct` can verify each entry actually maps
        // to the spine clip at its index (clip-for-clip, all-or-nothing) before
        // trusting it. Without a validated sidecar, or on any misalignment,
        // `reconstruct` derives a deterministic shared token from the resolved
        // source + asset resource ref instead (rev430 atomic C).
        let authoritativeClipLineage = assetState.map { state in
            state.clips.map {
                FinalCutProjectImport.ClipSourceLineage(
                    stableClipID: $0.clipID,
                    sourceInstanceID: $0.sourceInstanceID,
                    sourceMediaFrameCount: $0.sourceMediaFrameCount,
                    sourceURL: $0.sourceURL,
                    timelineStart: $0.timelineStart,
                    sourceStart: $0.sourceStart,
                    duration: $0.duration
                )
            }
        }
        let reconstructed = FinalCutProjectImport.reconstruct(
            parsed,
            authoritativeLineage: authoritativeClipLineage
        )
#if DEBUG
        fcpxmlOpenReconstructInvocations += 1
#endif
        phaseStartedUptime = logProjectOpenMainActorPhase(
            "canonical_timeline_reconstruct",
            source: "fcpxml_project_open",
            phaseStartedUptime: phaseStartedUptime,
            openStartedUptime: openStartedUptime,
            context: projectOpenTraceContext,
            fields: [
                "clip_count": .int(reconstructed.clips.count),
                "segment_count": .int(reconstructed.subtitles.count)
            ]
        )
        let fps = FrameClockSync.normalizeFPS(parsed.fps)
        let canonicalSRTURL = TaptionFCPXMLProjectWriter.srtSidecarURL(for: url)
        let canonicalSubtitles: [SubtitleSegment]?
        let subtitleSource: String
        if assetState != nil,
           let canonicalSRT = try? String(contentsOf: canonicalSRTURL, encoding: .utf8) {
            // Taption keeps one canonical subtitle document in the validated
            // assets SRT. FCPXML titles are an interoperability projection and
            // may be split at clip boundaries, so rebuilding the document from
            // those titles can grow or shift subtitles on every save/reopen.
            let parsedCanonicalSubtitles = SRTParser.parse(canonicalSRT)
            if let subtitleMetadata {
                let application = subtitleMetadata.applying(to: parsedCanonicalSubtitles)
                guard application.didApplySegmentMetadata else {
                    statusMessage = AppUIStrings.projectLoadFailed(
                        TaptionFCPXMLProjectAssetsError.invalidSubtitleMetadata
                            .localizedDescription
                    )
                    logAutomation(
                        "fcpxml_project_load_failed",
                        fields: [
                            "filename": .string(AutomationLogger.pathTail(url)),
                            "status": .string("error"),
                            "reason": .string("subtitle_metadata_mismatch")
                        ]
                    )
                    return false
                }
                canonicalSubtitles = application.subtitles
            } else {
                canonicalSubtitles = parsedCanonicalSubtitles
            }
#if DEBUG
            fcpxmlOpenSRTParseInvocations += 1
#endif
            subtitleSource = "canonical_assets_srt"
        } else {
            canonicalSubtitles = nil
            subtitleSource = "fcpxml_titles"
        }
        phaseStartedUptime = logProjectOpenMainActorPhase(
            "canonical_subtitle_resolution",
            source: "fcpxml_project_open",
            phaseStartedUptime: phaseStartedUptime,
            openStartedUptime: openStartedUptime,
            context: projectOpenTraceContext,
            fields: [
                "subtitle_source": .string(subtitleSource),
                "segment_count": .int((canonicalSubtitles ?? reconstructed.subtitles).count)
            ]
        )
        let persistsSourceProject =
            localProjectStore.isManagedProjectURL(url)
            || FileManager.default.fileExists(
                atPath: TaptionFCPXMLProjectWriter.manifestURL(for: url).path
            )
        let recognitionBaseline: WordCorrectionRecognitionBaseline?
        if persistsSourceProject, assetState != nil, !projectAssetStateWasReset {
            recognitionBaseline = try? TaptionFCPXMLProjectAssetsReader
                .validatedRecognitionBaseline(for: url)
        } else {
            recognitionBaseline = nil
        }
        applyOpenedFCPXMLProject(
            FCPXMLProjectOpenPlan(
                url: url,
                fps: fps,
                clips: reconstructed.clips,
                importedSubtitles: canonicalSubtitles ?? reconstructed.subtitles,
                clipTransitions: reconstructed.transitions,
                unsupportedTransitionLocations: reconstructed.unsupportedTransitionLocations,
                subtitleSource: subtitleSource,
                assetState: assetState,
                projectUserSettings: projectUserSettings,
                projectAssetStateWasReset: projectAssetStateWasReset,
                persistsSourceProject: persistsSourceProject,
                isFastPath: false,
                recognitionBaseline: recognitionBaseline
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
        // The load path publishes its own status message, so the recovery notice
        // has to be set last to survive. Someone whose interrupted save was
        // undone needs to know the project is one save older than they left it.
        switch saveRecovery {
        case .notNeeded:
            break
        case .forwardCommitted:
            statusMessage = AppUIStrings.projectSaveRecoveredForwardCommittedMessage
        case .rolledBack:
            statusMessage = AppUIStrings.projectSaveRecoveredRolledBackMessage
        }
        return true
    }

    /// The current compatibility adapter requires one positive-duration video
    /// spine and resolvable asset references. Fail before replacing any editor
    /// state when a foreign/partial XML does not meet that contract.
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
