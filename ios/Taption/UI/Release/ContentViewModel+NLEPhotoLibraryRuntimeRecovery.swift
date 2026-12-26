import AVFoundation
import Foundation
import Photos

extension ContentViewModel {
    func scheduleNLEPhotoLibraryRuntimeReattachmentIfNeeded(reason: String) {
        guard !nlePhotoLibraryRuntimeReattachmentTargets().isEmpty else { return }
        let projectOpenTraceContext = currentProjectOpenTraceContext()
        nlePhotoLibraryRuntimeReattachmentTask?.cancel()
        nlePhotoLibraryRuntimeReattachmentTask = Task { @MainActor [weak self, projectOpenTraceContext] in
            await self?.reattachNLEPhotoLibraryRuntimeAssets(
                reason: reason,
                projectOpenTraceContext: projectOpenTraceContext
            )
        }
    }

    func nlePhotoLibraryRuntimeReattachmentTargets() -> [(clipID: String, identifier: String)] {
        nleTimelineClips.compactMap { clip in
            guard nleRuntimeAssetByClipID[clip.id] == nil,
                  let sourceURL = clip.sourceURL,
                  let identifier = Self.photoLibraryIdentifier(from: sourceURL) else {
                return nil
            }
            return (clip.id, identifier)
        }
    }

    @discardableResult
    func reattachNLEPhotoLibraryRuntimeAssets(
        reason: String,
        projectOpenTraceContext: ProjectOpenTraceContext? = nil,
        loadAsset: @escaping (String) async throws -> PhotoLibraryVideoPlaybackAsset = { identifier in
            try await PhotoLibraryVideoPlaybackPipeline.load(localIdentifier: identifier)
        }
    ) async -> Int {
        let operationStartedAt = ProcessInfo.processInfo.systemUptime
        let targets = nlePhotoLibraryRuntimeReattachmentTargets()
        guard !targets.isEmpty else { return 0 }

        var reattachedClipIDs: [String] = []
        var failedClipIDs: [String] = []
        var failureReasons: [String] = []
        var resolvedByIdentifier: [String: Result<PhotoLibraryVideoPlaybackAsset, Error>] = [:]
        var clipSourceURLByID: [String: URL?] = Dictionary(
            uniqueKeysWithValues: nleTimelineClips.map { ($0.id, $0.sourceURL) }
        )
        for target in targets {
            if Task.isCancelled { break }
            let result: Result<PhotoLibraryVideoPlaybackAsset, Error>
            if let cached = resolvedByIdentifier[target.identifier] {
                result = cached
            } else {
                do {
                    let video = try await loadAsset(target.identifier)
                    result = .success(video)
                } catch {
                    result = .failure(error)
                }
                resolvedByIdentifier[target.identifier] = result
                // Refresh clip snapshot only after an actual suspension.
                clipSourceURLByID = Dictionary(
                    uniqueKeysWithValues: nleTimelineClips.map { ($0.id, $0.sourceURL) }
                )
            }
            switch result {
            case .success(let video):
                guard let sourceURLSlot = clipSourceURLByID[target.clipID] else {
                    failedClipIDs.append(target.clipID)
                    failureReasons.append("clip_removed")
                    continue
                }
                nleRuntimeAssetByClipID[target.clipID] = video.asset
                if let sourceURL = sourceURLSlot {
                    registerNLERuntimeSourceLease(sourceURL: sourceURL, for: target.clipID)
                }
                reattachedClipIDs.append(target.clipID)
            case .failure(let error):
                failedClipIDs.append(target.clipID)
                failureReasons.append(Self.photoLibraryReattachFailureReason(for: error))
            }
        }
        if Task.isCancelled { return reattachedClipIDs.count }
        var projectLevelFallbackAttachedCount = 0
        if reattachedClipIDs.isEmpty,
           !failedClipIDs.isEmpty,
           failureReasons.allSatisfy({ $0 == "asset_not_found" }) {
            projectLevelFallbackAttachedCount = await attachProjectLevelPhotoAssetAfterReattachFailure(
                failedClipIDs: failedClipIDs,
                failedIdentifiers: targets.map(\.identifier),
                loadAsset: loadAsset,
                projectOpenTraceContext: projectOpenTraceContext
            )
        }
        routePhotoLibraryReattachFailureIfNeeded(
            failureReasons: failureReasons,
            reattachedCount: reattachedClipIDs.count + projectLevelFallbackAttachedCount,
            context: "nle_runtime_reattachment"
        )

        let recoveredClipCount = reattachedClipIDs.count + projectLevelFallbackAttachedCount
        if recoveredClipCount > 0 {
            let startsPendingPlayback = pendingNLEMultisourcePlaybackAfterRuntimeReattach
            let preservesSelection = pendingNLEMultisourcePlaybackAfterRuntimeReattachPreservesSelection
            pendingNLEMultisourcePlaybackAfterRuntimeReattach = false
            pendingNLEMultisourcePlaybackAfterRuntimeReattachPreservesSelection = false
            scheduleNLEMultisourcePlayerRebuild(
                reason: "photo_library_runtime_reattached",
                focusFrame: videoState.currentFrame,
                startsPlaybackWhenReady: startsPendingPlayback,
                preservingSelectionForEditingOnPlaybackStart: preservesSelection,
                projectOpenTraceContext: projectOpenTraceContext
            )
        }
        logAutomation(
            "nle_photo_library_runtime_reattachment_completed",
            fields: fieldsWithProjectOpenTrace([
                "reason": .string(reason),
                "requested_clip_count": .int(targets.count),
                "reattached_clip_count": .int(reattachedClipIDs.count),
                "failed_clip_count": .int(failedClipIDs.count),
                "reattached_clip_ids": .string(Self.nleClipIDDiagnosticSummary(reattachedClipIDs)),
                "failed_clip_ids": .string(Self.nleClipIDDiagnosticSummary(failedClipIDs)),
                "failure_reasons": .string(failureReasons.joined(separator: ",")),
                "photo_access_status": .string(
                    Self.photoLibraryAccessOutcome(
                        for: PHPhotoLibrary.authorizationStatus(for: .readWrite)
                    ).rawValue
                ),
                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "photo_library_reattach_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: operationStartedAt)),
                "project_level_fallback_attached_clip_count": .int(projectLevelFallbackAttachedCount),
                "status": .string(
                    projectLevelFallbackAttachedCount > 0
                        ? "recovered_project_level_fallback"
                        : (recoveredClipCount == targets.count
                            ? "ok"
                            : (reattachedClipIDs.isEmpty ? "failed" : "partial"))
                )
            ], context: projectOpenTraceContext)
        )
        return recoveredClipCount
    }

    /// Last-resort project reopen recovery: every per-clip Photos identifier
    /// failed to fetch (`asset_not_found`) even though a project-level
    /// identifier is selected. Album projects saved with stale per-clip
    /// `ph://` sources hit this after the asset was re-picked or the library
    /// re-synced; the project-level identifier is then the only identity that
    /// still resolves, so load it once and fan it out across the failed clips
    /// when they all belong to one split-clip family.
    func attachProjectLevelPhotoAssetAfterReattachFailure(
        failedClipIDs: [String],
        failedIdentifiers: [String],
        loadAsset: (String) async throws -> PhotoLibraryVideoPlaybackAsset,
        projectOpenTraceContext: ProjectOpenTraceContext?
    ) async -> Int {
        let trimmedProjectIdentifier = selectedPhotoLibraryVideoIdentifier?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmedProjectIdentifier.isEmpty else { return 0 }
        let projectIdentifier = trimmedProjectIdentifier
        // The per-clip identifiers just failed; retrying the same identity at
        // the project level cannot succeed.
        guard !failedIdentifiers.contains(where: {
            Self.photoLibraryIdentifiersMatch($0, projectIdentifier)
        }) else {
            return 0
        }
        let failedClipRoots = Set(failedClipIDs.compactMap {
            Self.projectRuntimeSplitRootIdentity(for: $0)
        })
        guard failedClipRoots.count == 1 else { return 0 }
        do {
            let video = try await loadAsset(projectIdentifier)
            guard !Task.isCancelled else { return 0 }
            return attachNLEPhotoLibraryRuntimeAsset(
                video.asset,
                requestedIdentifier: projectIdentifier,
                reason: "photo_library_project_level_reattach_fallback",
                attachesUnidentifiedPhotoClips: true,
                unidentifiedPhotoClipIDRoots: failedClipRoots,
                schedulesPlayerRebuild: false,
                projectOpenTraceContext: projectOpenTraceContext
            )
        } catch {
            logAutomation(
                "nle_photo_library_project_level_reattach_fallback_failed",
                fields: fieldsWithProjectOpenTrace([
                    "context": .string("nle_runtime_reattachment"),
                    "failed_clip_count": .int(failedClipIDs.count),
                    "status": .string("error"),
                    "reason": .string(Self.photoLibraryReattachFailureReason(for: error))
                ], context: projectOpenTraceContext)
            )
            return 0
        }
    }

    static func photoLibraryReattachFailureReason(for error: Error) -> String {
        guard let pipelineError = error as? PhotoLibraryVideoPlaybackPipelineError else {
            return "load_failed"
        }
        switch pipelineError {
        case .missingIdentifier: return "missing_identifier"
        case .assetNotFound: return "asset_not_found"
        case .requestCancelled: return "request_cancelled"
        case .avAssetUnavailable: return "av_asset_unavailable"
        case .notAuthorized: return "not_authorized"
        case .photoKit: return "photokit_error"
        }
    }

    /// Owner-reported regression: album-video projects silently failed to
    /// reattach with no user-visible cause. Route the two actionable failure
    /// classes to their recovery UI.
    func routePhotoLibraryReattachFailureIfNeeded(
        failureReasons: [String],
        reattachedCount: Int,
        context: String
    ) {
        guard reattachedCount == 0, !failureReasons.isEmpty else { return }
        if failureReasons.contains("not_authorized") {
            presentPhotoLibraryAccessDeniedPrompt(context: context)
            return
        }
        if failureReasons.contains("asset_not_found"),
           PHPhotoLibrary.authorizationStatus(for: .readWrite) == .limited {
            presentPhotoLimitedLibraryPickerForMissingAssets(context: context)
            return
        }
        if failureReasons.contains("asset_not_found") {
            statusMessage = AppUIStrings.photoVideoOpenFailed(
                PhotoLibraryVideoPlaybackPipelineError.assetNotFound.localizedDescription
            )
            logAutomation(
                "nle_photo_library_runtime_reattachment_recovery_needed",
                fields: [
                    "context": .string(context),
                    "failure_reasons": .string(failureReasons.joined(separator: ",")),
                    "photo_access_status": .string(
                        Self.photoLibraryAccessOutcome(
                            for: PHPhotoLibrary.authorizationStatus(for: .readWrite)
                        ).rawValue
                    ),
                    "status": .string("missing_photo_asset")
                ]
            )
        }
    }

    @discardableResult
    func attachNLEPhotoLibraryRuntimeAsset(
        _ asset: AVAsset,
        requestedIdentifier: String,
        reason: String,
        attachesUnidentifiedPhotoClips: Bool = false,
        unidentifiedPhotoClipSourceIdentities: Set<String> = [],
        unidentifiedPhotoClipIDRoots: Set<String> = [],
        // The reattach fallback schedules its own rebuild afterwards with the
        // pending-playback flags; a second same-signature schedule here would
        // preempt it and drop the photo_library_runtime_reattached rebuild.
        schedulesPlayerRebuild: Bool = true,
        defersWaveformUntilPlayerReady: Bool = false,
        projectOpenTraceContext: ProjectOpenTraceContext? = nil
    ) -> Int {
        let candidateIdentifiers = Self.normalizedPhotoLibraryIdentifierCandidates(from: requestedIdentifier)
        guard !candidateIdentifiers.isEmpty else { return 0 }

        var attachedClipIDs: [String] = []
        var projectPhotoAttachedClipIDs: [String] = []
        for clip in nleTimelineClips {
            let clipIdentifierCandidates = Self.normalizedPhotoLibraryIdentifierCandidates(
                from: clip.sourceURL.flatMap(Self.photoLibraryIdentifier(from:))
            )
            let hasMatchingPhotoIdentifier = !clipIdentifierCandidates.isEmpty &&
                !candidateIdentifiers.isDisjoint(with: clipIdentifierCandidates)
            let shouldAttachProjectPhotoClip: Bool
            if attachesUnidentifiedPhotoClips && Self.isNLEVideoRuntimeClip(clip) {
                shouldAttachProjectPhotoClip = clipIdentifierCandidates.isEmpty
                    ? Self.canAttachUnidentifiedProjectPhotoClip(
                        clip,
                        allowedSourceIdentities: unidentifiedPhotoClipSourceIdentities,
                        allowedClipIDRoots: unidentifiedPhotoClipIDRoots
                    )
                    : Self.canAttachProjectLocalPhotoIdentifierClip(
                        clip,
                        identifierCandidates: clipIdentifierCandidates,
                        allowedClipIDRoots: unidentifiedPhotoClipIDRoots
                    )
            } else {
                shouldAttachProjectPhotoClip = false
            }
            guard hasMatchingPhotoIdentifier || shouldAttachProjectPhotoClip else {
                continue
            }
            if let sourceURL = clip.sourceURL,
               !sourceURL.absoluteString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                registerNLERuntimeSourceLease(sourceURL: sourceURL, for: clip.id)
            }
            nleRuntimeAssetByClipID[clip.id] = asset
            attachedClipIDs.append(clip.id)
            if shouldAttachProjectPhotoClip && !hasMatchingPhotoIdentifier {
                projectPhotoAttachedClipIDs.append(clip.id)
            }
        }
        guard !attachedClipIDs.isEmpty else { return 0 }

        let healedClipCount = healNLEPhotoClipSourceIdentifiers(
            clipIDs: projectPhotoAttachedClipIDs,
            workingIdentifier: requestedIdentifier,
            projectOpenTraceContext: projectOpenTraceContext
        )
        nlePhotoLibraryRuntimeReattachmentTask?.cancel()
        nlePhotoLibraryRuntimeReattachmentTask = nil
        if schedulesPlayerRebuild {
            scheduleNLEMultisourcePlayerRebuild(
                reason: reason,
                focusFrame: videoState.currentFrame,
                defersWaveformUntilPlayerReady: defersWaveformUntilPlayerReady,
                projectOpenTraceContext: projectOpenTraceContext
            )
        }
        logAutomation(
            "nle_photo_library_runtime_asset_attached",
            fields: fieldsWithProjectOpenTrace([
                "reason": .string(reason),
                "requested_identifier_present": .bool(true),
                "attached_clip_count": .int(attachedClipIDs.count),
                "attached_clip_ids": .string(Self.nleClipIDDiagnosticSummary(attachedClipIDs)),
                "attached_unidentified_photo_clips": .bool(attachesUnidentifiedPhotoClips),
                "unidentified_photo_clip_source_identity_count": .int(unidentifiedPhotoClipSourceIdentities.count),
                "unidentified_photo_clip_id_root_count": .int(unidentifiedPhotoClipIDRoots.count),
                "healed_source_identifier_clip_count": .int(healedClipCount),
                "status": .string("ok")
            ], context: projectOpenTraceContext)
        )
        return attachedClipIDs.count
    }

    @discardableResult
    func healNLEPhotoClipSourceIdentifiers(
        clipIDs: [String],
        workingIdentifier: String,
        projectOpenTraceContext: ProjectOpenTraceContext? = nil
    ) -> Int {
        guard !clipIDs.isEmpty else { return 0 }
        // DEX-184: heal into the path-form `ph:///…` (empty authority,
        // `.alphanumerics`) so the healed clip URL round-trips its
        // case-sensitive PHAsset id instead of re-corrupting it via the host.
        let encoded = workingIdentifier.addingPercentEncoding(withAllowedCharacters: .alphanumerics)
            ?? workingIdentifier
        guard let healedURL = URL(string: "ph:///\(encoded)") else { return 0 }
        let healTargets = Set(clipIDs)
        var healedClipIDs: [String] = []
        nleTimelineClips = nleTimelineClips.map { clip in
            guard healTargets.contains(clip.id), clip.sourceURL != healedURL else { return clip }
            healedClipIDs.append(clip.id)
            return Self.replacingClipSourceURL(clip, with: healedURL)
        }
        guard !healedClipIDs.isEmpty else { return 0 }
        for clipID in healedClipIDs {
            registerNLERuntimeSourceLease(sourceURL: healedURL, for: clipID)
        }
        refreshNLETimelineUnsavedChanges()
        logAutomation(
            "nle_photo_clip_source_identifier_healed",
            fields: fieldsWithProjectOpenTrace([
                "healed_clip_count": .int(healedClipIDs.count),
                "healed_clip_ids": .string(Self.nleClipIDDiagnosticSummary(healedClipIDs)),
                "status": .string("ok")
            ], context: projectOpenTraceContext)
        )
        return healedClipIDs.count
    }

    static func canAttachUnidentifiedProjectPhotoClip(
        _ clip: AISSProjectMappedClip,
        allowedSourceIdentities: Set<String>,
        allowedClipIDRoots: Set<String>
    ) -> Bool {
        if !allowedSourceIdentities.isEmpty,
           let sourceURL = clip.sourceURL,
           allowedSourceIdentities.contains(runtimeSourceIdentity(for: sourceURL)) {
            return true
        }
        guard !allowedClipIDRoots.isEmpty,
              let clipIDRoot = projectRuntimeSplitRootIdentity(for: clip.id) else {
            return false
        }
        return allowedClipIDRoots.contains(clipIDRoot)
    }

    static func canAttachProjectLocalPhotoIdentifierClip(
        _ clip: AISSProjectMappedClip,
        identifierCandidates: Set<String>,
        allowedClipIDRoots: Set<String>
    ) -> Bool {
        guard !allowedClipIDRoots.isEmpty else { return false }
        if identifierCandidates.contains(where: { identifier in
            guard let root = projectLocalPhotoIdentifierRoot(for: identifier) else { return false }
            return allowedClipIDRoots.contains(root)
        }) {
            return true
        }
        // Stale real-format Photos identifier: the clip's identifier fetches
        // nothing, so its split lineage is the remaining restore identity.
        // Callers only pass a non-empty root set after collapsing the project
        // to a single trusted split family.
        guard let clipIDRoot = projectRuntimeSplitRootIdentity(for: clip.id) else { return false }
        return allowedClipIDRoots.contains(clipIDRoot)
    }

}
