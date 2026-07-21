import AVFoundation
import Foundation
import Photos

extension ContentViewModel {
    func refreshNLETimelinePresentation(
        focusFrame: Int,
        sourceName: String,
        resolution: CGSize,
        details: VideoFileExtendedMetadata,
        sourceTimecode: VideoSourceTimecode?
    ) {
        let totalFrames = nleTimelineClips.map(\.timelineEndFrame).max() ?? 0
        guard totalFrames > 0 else { return }
        let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        let clampedFocusFrame = FrameClockSync.clampedFrame(focusFrame, totalFrames: totalFrames)
        videoState = VideoPresentationState(
            currentTime: FrameClockSync.time(for: clampedFocusFrame, fps: fps),
            duration: FrameClockSync.time(for: totalFrames, fps: fps),
            currentFrame: clampedFocusFrame,
            totalFrames: totalFrames,
            fps: fps,
            resolution: resolution,
            sourceName: nleTimelineClips.count > 1 ? "\(nleTimelineClips.count) clips" : sourceName,
            details: details,
            sourceTimecode: sourceTimecode
        )
        timelineCutBoundaryCandidates = TimelineCutBoundaryCandidateStore.projectMetadata(
            clips: nleTimelineClips,
            cutBoundaries: [],
            totalFrames: totalFrames
        )
    }

    func registerNLERuntimeMedia(
        asset: AVAsset?,
        sourceURL: URL?,
        for clipID: String
    ) {
        if let asset {
            nleRuntimeAssetByClipID[clipID] = asset
        }
        registerNLERuntimeSourceLease(sourceURL: sourceURL, for: clipID)
    }

    func reconcileNLERuntimeAssets(
        previousClips: [AISSProjectMappedClip],
        updatedClips: [AISSProjectMappedClip]
    ) {
        var nextAssets: [String: AVAsset] = [:]
        nextAssets.reserveCapacity(updatedClips.count)
        var nextSourceKeys: [String: String] = [:]
        nextSourceKeys.reserveCapacity(updatedClips.count)
        for clip in updatedClips {
            if let asset = nleRuntimeAssetByClipID[clip.id] {
                nextAssets[clip.id] = asset
            }
            if let sourceKey = nleClipSourceKeyByID[clip.id] {
                nextSourceKeys[clip.id] = sourceKey
            }
            if nextAssets[clip.id] == nil || nextSourceKeys[clip.id] == nil {
                if let sourceClip = previousClips.first(where: { isSameRuntimeMedia($0, clip) }) {
                    if nextAssets[clip.id] == nil,
                       let sourceAsset = nleRuntimeAssetByClipID[sourceClip.id] {
                        nextAssets[clip.id] = sourceAsset
                    }
                    if nextSourceKeys[clip.id] == nil,
                       let sourceKey = nleClipSourceKeyByID[sourceClip.id] {
                        nextSourceKeys[clip.id] = sourceKey
                    }
                }
            }
            if nextSourceKeys[clip.id] == nil {
                registerNLERuntimeSourceLease(sourceURL: clip.sourceURL, for: clip.id)
                if let sourceKey = nleClipSourceKeyByID[clip.id] {
                    nextSourceKeys[clip.id] = sourceKey
                }
            }
            if nextAssets[clip.id] == nil,
               let fileBackedAsset = fileBackedRuntimeAsset(for: clip) {
                nextAssets[clip.id] = fileBackedAsset
            }
        }
        nleRuntimeAssetByClipID = nextAssets
        nleClipSourceKeyByID = nextSourceKeys
        pruneUnusedNLERuntimeSourceLeases()
    }

    func fileBackedRuntimeAsset(for clip: AISSProjectMappedClip) -> AVAsset? {
        guard let sourceURL = resolvedFileBackedRuntimeURL(for: clip) else {
            return nil
        }
        return AVURLAsset(url: sourceURL)
    }

    func resolvedFileBackedRuntimeURL(for clip: AISSProjectMappedClip) -> URL? {
        guard let sourceURL = clip.sourceURL,
              sourceURL.isFileURL else {
            return nil
        }
        let sourceKey = Self.nleRuntimeSourceKey(for: sourceURL)
        if let resolvedURL = nleResolvedSourceURLByKey[sourceKey],
           FileManager.default.fileExists(atPath: resolvedURL.path) {
            return resolvedURL
        }
        if let resolvedAccess = nleSourceAccessStore.resolvedAccess(
            sourceKey: sourceKey,
            fallbackURL: sourceURL
        ) {
            nleResolvedSourceURLByKey[sourceKey] = resolvedAccess.url
            if resolvedAccess.didAccessSecurityScope {
                nleSecurityScopedSourceURLByKey[sourceKey] = resolvedAccess.url
            }
            if FileManager.default.fileExists(atPath: resolvedAccess.url.path) {
                return resolvedAccess.url
            }
        }
        let fallbackURL = sourceURL.standardizedFileURL
        guard FileManager.default.fileExists(atPath: fallbackURL.path) else {
            return nil
        }
        nleResolvedSourceURLByKey[sourceKey] = fallbackURL
        return fallbackURL
    }

    func isSameRuntimeMedia(
        _ lhs: AISSProjectMappedClip,
        _ rhs: AISSProjectMappedClip
    ) -> Bool {
        if let lhsURL = lhs.sourceURL, let rhsURL = rhs.sourceURL {
            return Self.nleRuntimeSourceKey(for: lhsURL) == Self.nleRuntimeSourceKey(for: rhsURL)
        }
        return lhs.sourceURL == nil &&
            rhs.sourceURL == nil &&
            lhs.kind == rhs.kind &&
            lhs.displayName == rhs.displayName
    }

    static func nleRuntimeSourceKey(for url: URL) -> String {
        if url.isFileURL {
            return NLESourceAccessStore.sourceKey(for: url)
        }
        return url.absoluteString
            .precomposedStringWithCanonicalMapping
            .lowercased()
    }

    func registerNLERuntimeSourceLease(sourceURL: URL?, for clipID: String) {
        guard let sourceURL else { return }
        let sourceKey = Self.nleRuntimeSourceKey(for: sourceURL)
        nleClipSourceKeyByID[clipID] = sourceKey
        guard sourceURL.isFileURL else { return }
        if FileManager.default.fileExists(atPath: sourceURL.path) {
            _ = nleSourceAccessStore.recordSource(url: sourceURL, sourceKey: sourceKey)
        }
        if let activeURL = nleSecurityScopedSourceURLByKey[sourceKey] {
            nleResolvedSourceURLByKey[sourceKey] = activeURL
            return
        }
        if let resolvedAccess = nleSourceAccessStore.resolvedAccess(
            sourceKey: sourceKey,
            fallbackURL: sourceURL
        ) {
            nleResolvedSourceURLByKey[sourceKey] = resolvedAccess.url
            if resolvedAccess.didAccessSecurityScope {
                nleSecurityScopedSourceURLByKey[sourceKey] = resolvedAccess.url
            }
            return
        }
        nleResolvedSourceURLByKey[sourceKey] = sourceURL.standardizedFileURL
        guard nleSecurityScopedSourceURLByKey[sourceKey] == nil else { return }
        if sourceURL.startAccessingSecurityScopedResource() {
            nleSecurityScopedSourceURLByKey[sourceKey] = sourceURL
        }
    }

    func pruneUnusedNLERuntimeSourceLeases() {
        let activeSourceKeys = Set(nleClipSourceKeyByID.values)
        let staleSourceKeys = nleSecurityScopedSourceURLByKey.keys.filter { !activeSourceKeys.contains($0) }
        for sourceKey in staleSourceKeys {
            guard let sourceURL = nleSecurityScopedSourceURLByKey[sourceKey] else { continue }
            sourceURL.stopAccessingSecurityScopedResource()
            nleSecurityScopedSourceURLByKey[sourceKey] = nil
        }
        nleResolvedSourceURLByKey = nleResolvedSourceURLByKey.filter { activeSourceKeys.contains($0.key) }
    }

    func clearNLERuntimeMediaRegistry() {
        nlePhotoLibraryRuntimeReattachmentTask?.cancel()
        nlePhotoLibraryRuntimeReattachmentTask = nil
        nleRuntimeAssetByClipID = [:]
        nleClipSourceKeyByID = [:]
        nleSecurityScopedSourceURLByKey.values.forEach { $0.stopAccessingSecurityScopedResource() }
        nleSecurityScopedSourceURLByKey = [:]
        nleResolvedSourceURLByKey = [:]
    }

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
        for target in targets {
            if Task.isCancelled { break }
            do {
                let video = try await loadAsset(target.identifier)
                guard nleTimelineClips.contains(where: { $0.id == target.clipID }) else {
                    failedClipIDs.append(target.clipID)
                    failureReasons.append("clip_removed")
                    continue
                }
                nleRuntimeAssetByClipID[target.clipID] = video.asset
                if let sourceURL = nleTimelineClips.first(where: { $0.id == target.clipID })?.sourceURL {
                    registerNLERuntimeSourceLease(sourceURL: sourceURL, for: target.clipID)
                }
                reattachedClipIDs.append(target.clipID)
            } catch {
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

    /// Compact, bounded representation of a clip-ID list for diagnostic logs.
    ///
    /// NLE clip IDs encode their full cut lineage
    /// (`clip_0_001_cut_3269_cut_3589_…`), so a raw `joined(",")` of dozens of
    /// deeply-cut clips can exceed 30 KB on a single log line and bloats the
    /// automation journal (multi-MB). This keeps a bounded sample, shortening
    /// each long ID to `head…tail` so both the base clip and the most recent
    /// cut stay visible, and reports how many were elided.
    static func nleClipIDDiagnosticSummary(
        _ ids: [String],
        sampleLimit: Int = 8,
        maxIDLength: Int = 48
    ) -> String {
        guard !ids.isEmpty else { return "" }
        let sample = ids.prefix(sampleLimit).map { id -> String in
            guard id.count > maxIDLength else { return id }
            let head = id.prefix(max(0, maxIDLength - 12))
            let tail = id.suffix(9)
            return "\(head)…\(tail)"
        }
        var summary = sample.joined(separator: ",")
        if ids.count > sampleLimit {
            summary += ",+\(ids.count - sampleLimit)_more"
        }
        return summary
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

    static func replacingClipSourceURL(
        _ clip: AISSProjectMappedClip,
        with sourceURL: URL
    ) -> AISSProjectMappedClip {
        AISSProjectMappedClip(
            id: clip.id,
            timelineTrackID: clip.timelineTrackID,
            timelineTrackType: clip.timelineTrackType,
            timelineTrackOrder: clip.timelineTrackOrder,
            order: clip.order,
            kind: clip.kind,
            sourceURL: sourceURL,
            displayName: clip.displayName,
            timelineStartFrame: clip.timelineStartFrame,
            timelineEndFrame: clip.timelineEndFrame,
            timelineStart: clip.timelineStart,
            timelineEnd: clip.timelineEnd,
            sourceFrameCount: clip.sourceFrameCount,
            sourceDuration: clip.sourceDuration,
            sourceStartFrame: clip.sourceStartFrame,
            sourceEndFrame: clip.sourceEndFrame,
            sourceStart: clip.sourceStart,
            sourceEnd: clip.sourceEnd,
            sourceMediaFrameCount: clip.sourceMediaFrameCount,
            sourceMediaDuration: clip.sourceMediaDuration,
            fps: clip.fps,
            sourceSize: clip.sourceSize,
            // Photo source-URL healing derives from the same instance; keep the
            // lineage so a healed clip still shares with its split siblings.
            sourceInstanceID: clip.sourceInstanceID
        )
    }

    static func isNLEVideoRuntimeClip(_ clip: AISSProjectMappedClip) -> Bool {
        clip.kind == .video ||
            clip.timelineTrackType == "video"
    }

    static func nlePlayerItemStatus(_ status: AVPlayerItem.Status?) -> String {
        switch status {
        case .readyToPlay?:
            return "ready_to_play"
        case .failed?:
            return "failed"
        case .unknown?:
            return "unknown"
        case nil:
            return "none"
        @unknown default:
            return "unknown"
        }
    }

    /// Truthful player readiness: the current item exists AND its status is
    /// `.readyToPlay`. Player existence alone is not readiness — a fresh
    /// `AVPlayer` reports a non-nil player while `currentItem.status` is still
    /// `.unknown` for the ~21 s the composition takes to reach ready in the
    /// owner project-open log. Every `is_player_ready` field uses this.
    static func nlePlayerIsReady(_ status: AVPlayerItem.Status?) -> Bool {
        status == .readyToPlay
    }

    /// Bounded observation window for reaching a terminal `currentItem.status`
    /// (C7). Long enough to capture the owner project-open case where the
    /// composition player existed ~21.7 s before its item reached `.readyToPlay`
    /// — replacing the previous 1-second poll that logged a premature "timeout".
    static let nlePlayerReadinessObservationTimeoutSeconds: Double = 45

    enum NLEPlayerReadinessOutcome: String, Equatable, Sendable {
        case ready
        case failed
        case cancelled
        case timedOut
    }

    struct NLEPlayerReadinessResolution: Equatable, Sendable {
        let outcome: NLEPlayerReadinessOutcome
        let elapsedSeconds: Double
        let observedTransitionCount: Int
    }

    /// Pure reducer over time-stamped item-status transitions (C7). Records the
    /// terminal milestone (`ready` / `failed`) at the instant it actually occurs
    /// — even when that is far past a naive 1-second poll (the owner log reached
    /// ready ~21.7 s in). A still-`.unknown` status never ends observation early;
    /// only a real bounded timeout or an explicit cancel does. A terminal status
    /// arriving after the timeout is reported as `timedOut`, not `ready`.
    static func resolveNLEPlayerReadiness(
        transitions: [(elapsedSeconds: Double, status: AVPlayerItem.Status)],
        timeoutSeconds: Double,
        cancelledAtSeconds: Double? = nil
    ) -> NLEPlayerReadinessResolution {
        var observed = 0
        for transition in transitions {
            let elapsed = transition.elapsedSeconds
            if let cancelledAt = cancelledAtSeconds,
               cancelledAt <= timeoutSeconds,
               cancelledAt <= elapsed {
                return NLEPlayerReadinessResolution(
                    outcome: .cancelled,
                    elapsedSeconds: cancelledAt,
                    observedTransitionCount: observed
                )
            }
            if elapsed > timeoutSeconds { break }
            observed += 1
            switch transition.status {
            case .readyToPlay:
                return NLEPlayerReadinessResolution(
                    outcome: .ready,
                    elapsedSeconds: elapsed,
                    observedTransitionCount: observed
                )
            case .failed:
                return NLEPlayerReadinessResolution(
                    outcome: .failed,
                    elapsedSeconds: elapsed,
                    observedTransitionCount: observed
                )
            default:
                continue
            }
        }
        if let cancelledAt = cancelledAtSeconds, cancelledAt <= timeoutSeconds {
            return NLEPlayerReadinessResolution(
                outcome: .cancelled,
                elapsedSeconds: cancelledAt,
                observedTransitionCount: observed
            )
        }
        return NLEPlayerReadinessResolution(
            outcome: .timedOut,
            elapsedSeconds: timeoutSeconds,
            observedTransitionCount: observed
        )
    }

    /// Async KVO bridge: observes `item.status` and returns the terminal status
    /// (`.readyToPlay` / `.failed`) as soon as it arrives, or `nil` on the
    /// bounded timeout. Unlike a fixed poll, this waits for the real milestone,
    /// so a 21+ second ready is recorded truthfully. The observation is always
    /// invalidated (stream termination) whichever branch wins.
    nonisolated static func observeNLEItemStatusUntilTerminal(
        _ item: AVPlayerItem,
        timeoutSeconds: Double
    ) async -> AVPlayerItem.Status? {
        let (stream, continuation) = AsyncStream.makeStream(of: AVPlayerItem.Status.self)
        let observation = item.observe(\.status, options: [.initial, .new]) { observed, _ in
            continuation.yield(observed.status)
        }
        defer {
            observation.invalidate()
            continuation.finish()
        }
        return await awaitTerminalItemStatus(statuses: stream, timeoutSeconds: timeoutSeconds)
    }

    /// Injectable async seam under the KVO bridge (C4). Consumes item-status
    /// transitions from `statuses` and returns the terminal
    /// (`.readyToPlay` / `.failed`) as soon as it arrives, or `nil` when the
    /// bounded timeout elapses first or the stream finishes with no terminal
    /// (the item was replaced / invalidated). The production path feeds a
    /// KVO-backed stream and a real sleep; a test feeds a synthetic stream and an
    /// injected `sleep` to verify ready-21.7s, failed, 45s-timeout, item
    /// replacement and cancel cleanup deterministically — the same seam, not a
    /// parallel mock.
    nonisolated static func awaitTerminalItemStatus(
        statuses: AsyncStream<AVPlayerItem.Status>,
        timeoutSeconds: Double,
        sleep: @Sendable @escaping (Double) async -> Void = { seconds in
            try? await Task.sleep(
                nanoseconds: UInt64(max(0, seconds) * 1_000_000_000)
            )
        }
    ) async -> AVPlayerItem.Status? {
        await withTaskGroup(of: AVPlayerItem.Status?.self) { group in
            group.addTask {
                for await status in statuses {
                    if status == .readyToPlay || status == .failed {
                        return status
                    }
                }
                return nil
            }
            group.addTask {
                await sleep(timeoutSeconds)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    /// Cancels any in-flight composition build / player rebuild and releases the
    /// pending-playback + in-flight-request + readiness-observation references,
    /// emitting **exactly one** terminal `nle_multisource_composition_superseded`
    /// diagnostic when there was live work to cancel (C1). Idempotent: a second
    /// call with nothing in flight logs nothing and mutates nothing, so a project
    /// switch followed by the next rebuild's supersede path never double-logs.
    @discardableResult
    func cancelInFlightNLEMultisourceComposition(
        reason: String,
        superseding: String,
        supersedingGeneration: Int
    ) -> Bool {
        // C1: a composition supersede also cancels the owned source-reuse task,
        // since its resident/in-flight peaks would publish against the old
        // waveform request. Done unconditionally (before the has-work guard) so
        // a stale reuse is dropped even when no composition build is in flight.
        cancelInFlightNLESourceReuse()
        let hadTask = nleMultisourceCompositionTask != nil
        let superseded = nleMultisourceCompositionInFlightRequest
        let hadPendingPlayback = pendingNLEMultisourcePlaybackGeneration != nil
        let hadReadinessObservation = nleMultisourceReadinessObservationTask != nil
        guard hadTask || superseded != nil || hadPendingPlayback || hadReadinessObservation else {
            return false
        }
        nleMultisourceCompositionTask?.cancel()
        nleMultisourceCompositionTask = nil
        nleMultisourceReadinessObservationTask?.cancel()
        nleMultisourceReadinessObservationTask = nil
        // C4 terminal-once: mark the superseded build's generation terminal so
        // its late completion (stale / failed / cancelled) does not emit a second
        // `rebuild_*` terminal. If it was already terminal (e.g. it just finished
        // ok before this supersede), do not emit a duplicate `superseded` either.
        if let supersededGeneration = superseded?.generation,
           recordNLEMultisourceBuildTerminal(supersededGeneration) {
            logAutomation(
                "nle_multisource_composition_superseded",
                fields: [
                    "superseded_generation": .int(supersededGeneration),
                    "superseded_reason": .string(superseded?.reason ?? "none"),
                    "superseding_generation": .int(supersedingGeneration),
                    "superseding_reason": .string(reason),
                    "superseding_source": .string(superseding),
                    "had_in_flight_task": .bool(hadTask),
                    "had_pending_playback": .bool(hadPendingPlayback),
                    "had_readiness_observation": .bool(hadReadinessObservation),
                    "status": .string("cancelled")
                ]
            )
        } else if superseded == nil {
            // No in-flight request generation to attribute (only pending playback
            // / readiness observation existed); still record the supersede event.
            logAutomation(
                "nle_multisource_composition_superseded",
                fields: [
                    "superseded_generation": .int(-1),
                    "superseded_reason": .string("none"),
                    "superseding_generation": .int(supersedingGeneration),
                    "superseding_reason": .string(reason),
                    "superseding_source": .string(superseding),
                    "had_in_flight_task": .bool(hadTask),
                    "had_pending_playback": .bool(hadPendingPlayback),
                    "had_readiness_observation": .bool(hadReadinessObservation),
                    "status": .string("cancelled")
                ]
            )
        }
        nleMultisourceCompositionInFlightRequest = nil
        pendingNLEMultisourcePlaybackGeneration = nil
        pendingNLEMultisourcePlaybackPreservesSelection = false
        return true
    }

    /// C4: records that build `generation` has emitted its single terminal
    /// diagnostic. Returns `true` the first time (the caller should log), `false`
    /// on any subsequent terminal for the same generation (the caller must stay
    /// silent but may still clean up). The retained set is bounded so it never
    /// grows unbounded across a long editing session.
    @discardableResult
    func recordNLEMultisourceBuildTerminal(_ generation: Int) -> Bool {
        guard !nleMultisourceBuildTerminalGenerations.contains(generation) else {
            return false
        }
        nleMultisourceBuildTerminalGenerations.insert(generation)
        if nleMultisourceBuildTerminalGenerations.count > 128 {
            // Drop the oldest (smallest) generations; only recent generations can
            // still have an in-flight completion racing a supersede.
            let cutoff = generation - 64
            nleMultisourceBuildTerminalGenerations = nleMultisourceBuildTerminalGenerations
                .filter { $0 > cutoff }
        }
        return true
    }

    /// P2 deinit-capable terminal-aware NLE teardown. Funnels through the same
    /// supersede path `clearNLETimeline` / `closeCurrentVideo` / `exitEditorSession`
    /// use, so tearing the model down records **exactly one** in-flight composition
    /// terminal and **exactly one** source-reuse terminal (with real P1-1 timing),
    /// releases the retained source extraction (dropping its captured 30-minute
    /// decode / AVAsset ref) and cancels the bounded 45 s readiness observation —
    /// instead of a bare handle `.cancel()` that emits no terminal and can leave the
    /// retained extraction / readiness observer alive past teardown. Idempotent, so
    /// a deinit after an explicit clear/close is a no-op. `@MainActor`; the model's
    /// *isolated* deinit runs on the main actor for every last-release executor and
    /// calls this directly (no `Thread.isMainThread` branch, no
    /// `MainActor.assumeIsolated`), so a main-actor and an off-main last release tear
    /// down identically.
    func performNLEDeinitTerminalTeardown() {
        cancelInFlightNLEMultisourceComposition(
            reason: "deinit",
            superseding: "deinit",
            supersedingGeneration: nleMultisourceCompositionGeneration
        )
        // `cancelInFlightNLEMultisourceComposition` already cancels the owned
        // source-reuse (claiming its terminal + releasing the retained extraction)
        // and the readiness observation. Drop any residual per-attempt bookkeeping
        // so no captured latch / timing state / retained handle survives teardown.
        nleSourceReuseTask?.cancel()
        nleSourceReuseTask = nil
        nleSourceReuseActiveGeneration = nil
        nleSourceReuseTerminalLatches.removeAll()
        nleSourceReuseTimingStates.removeAll()
        releaseRetainedNLESourceExtraction(status: "released_deinit")
        nleMultisourceReadinessObservationTask?.cancel()
        nleMultisourceReadinessObservationTask = nil
    }

    static func nlePlayerTimeControlStatus(_ status: AVPlayer.TimeControlStatus?) -> String {
        switch status {
        case .paused?:
            return "paused"
        case .waitingToPlayAtSpecifiedRate?:
            return "waiting"
        case .playing?:
            return "playing"
        case nil:
            return "none"
        @unknown default:
            return "unknown"
        }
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

    @discardableResult
    func scheduleNLEMultisourcePlayerRebuildForPlaybackIfNeeded(
        preservingSelectionForEditing: Bool
    ) -> Bool {
        guard player == nil,
              nleTimelineClips.count > 1,
              max(videoState.totalFrames, nleTimelineTotalFrames) > 0 else {
            return false
        }
        if let pendingGeneration = pendingNLEMultisourcePlaybackGeneration,
           pendingGeneration == nleMultisourceCompositionGeneration,
           nleMultisourceCompositionTask != nil {
            pendingNLEMultisourcePlaybackPreservesSelection =
                pendingNLEMultisourcePlaybackPreservesSelection || preservingSelectionForEditing
            logAutomation(
                "nle_multisource_composition_rebuild_playback_request_reused",
                fields: [
                    "reason": .string("playback_toggle_missing_player"),
                    "generation": .int(pendingGeneration),
                    "clip_count": .int(nleTimelineClips.count),
                    "preserves_selection": .bool(pendingNLEMultisourcePlaybackPreservesSelection),
                    "status": .string("pending")
                ]
            )
            return true
        }
        scheduleNLEMultisourcePlayerRebuild(
            reason: "playback_toggle_missing_player",
            focusFrame: videoState.currentFrame,
            startsPlaybackWhenReady: true,
            preservingSelectionForEditingOnPlaybackStart: preservingSelectionForEditing
        )
        return true
    }

    func scheduleNLEMultisourcePlayerRebuild(
        reason: String,
        focusFrame: Int? = nil,
        preservesExistingSpeechRanges: Bool = false,
        preservesExistingWaveform: Bool = false,
        startsPlaybackWhenReady: Bool = false,
        preservingSelectionForEditingOnPlaybackStart: Bool = false,
        projectOpenTraceContext: ProjectOpenTraceContext? = nil
    ) {
        let clips = nleTimelineClips
        guard !clips.isEmpty, clips.count > 1 || nleMultisourceCompositionGeneration > 0 else { return }
        let timelineFPS = nleTimelinePrimaryFPS
        let compositionCacheKey = Self.nleMultisourceWaveformCacheKey(
            clips: clips,
            timelineFPS: timelineFPS
        )
        if isNLEMultisourceCompositionReady(cacheKey: compositionCacheKey) {
            let targetFrame = focusFrame ?? videoState.currentFrame
            let clampedFrame = FrameClockSync.clampedFrame(
                targetFrame,
                totalFrames: max(videoState.totalFrames, nleTimelineTotalFrames)
            )
            if focusFrame != nil, clampedFrame != videoState.currentFrame {
                seek(toFrame: clampedFrame, exact: true, clearsSelection: false)
            }
            if startsPlaybackWhenReady {
                startPlaybackAfterNLEMultisourceRebuild(
                    preservingSelectionForEditing: preservingSelectionForEditingOnPlaybackStart
                )
            }
            pendingNLEMultisourcePlaybackGeneration = nil
            pendingNLEMultisourcePlaybackPreservesSelection = false
            logAutomation(
                "nle_multisource_composition_rebuild_skipped",
                fields: fieldsWithProjectOpenTrace([
                    "reason": .string(reason),
                    "clip_count": .int(clips.count),
                    "cache_key": .string(compositionCacheKey),
                    "is_player_ready": .bool(Self.nlePlayerIsReady(player?.currentItem?.status)),
                    "target_frame": .int(clampedFrame),
                    "starts_playback_when_ready": .bool(startsPlaybackWhenReady),
                    "preserves_existing_speech_ranges": .bool(preservesExistingSpeechRanges),
                    "status": .string("current_signature_ready")
                ], context: projectOpenTraceContext)
            )
            return
        }
        loadedMediaRuntimeOverrides = LoadedMediaRuntimeOverrides(
            exportSource: nil,
            waveformSourceID: loadedMediaRuntimeOverrides?.waveformSourceID,
            waveformCacheKey: loadedMediaRuntimeOverrides?.waveformCacheKey
        )
        let missingClipIDs = clips.compactMap { clip -> String? in
            if nleRuntimeAssetByClipID[clip.id] != nil {
                return nil
            }
            if resolvedFileBackedRuntimeURL(for: clip) != nil {
                return nil
            }
            return clip.id
        }
        guard missingClipIDs.isEmpty else {
            if startsPlaybackWhenReady {
                pendingNLEMultisourcePlaybackAfterRuntimeReattach = true
                pendingNLEMultisourcePlaybackAfterRuntimeReattachPreservesSelection =
                    pendingNLEMultisourcePlaybackAfterRuntimeReattachPreservesSelection
                    || preservingSelectionForEditingOnPlaybackStart
            }
            logAutomation(
                "nle_multisource_composition_rebuild_skipped",
                fields: fieldsWithProjectOpenTrace([
                    "reason": .string(reason),
                    "clip_count": .int(clips.count),
                    "missing_clip_ids": .string(Self.nleClipIDDiagnosticSummary(missingClipIDs)),
                    "missing_clip_count": .int(missingClipIDs.count),
                    "starts_playback_when_ready": .bool(startsPlaybackWhenReady),
                    "pending_playback_after_runtime_reattach": .bool(
                        pendingNLEMultisourcePlaybackAfterRuntimeReattach
                    ),
                    "status": .string("missing_runtime_asset")
                ], context: projectOpenTraceContext)
            )
            return
        }

        let targetFrame = focusFrame ?? videoState.currentFrame
        if var inFlight = nleMultisourceCompositionInFlightRequest,
           inFlight.cacheKey == compositionCacheKey,
           inFlight.generation == nleMultisourceCompositionGeneration,
           nleMultisourceCompositionTask != nil {
            let previousTargetFrame = inFlight.targetFrame
            inFlight.targetFrame = targetFrame
            inFlight.preservesExistingSpeechRanges =
                inFlight.preservesExistingSpeechRanges || preservesExistingSpeechRanges
            // Only reuse resident peaks if EVERY coalesced request is same-source
            // (a split). If any coalesced sibling changes audio topology, force the
            // full reload so peaks stay correct.
            inFlight.preservesExistingWaveform =
                inFlight.preservesExistingWaveform && preservesExistingWaveform
            inFlight.startsPlaybackWhenReady =
                inFlight.startsPlaybackWhenReady || startsPlaybackWhenReady
            inFlight.preservingSelectionForEditingOnPlaybackStart =
                inFlight.preservingSelectionForEditingOnPlaybackStart
                || preservingSelectionForEditingOnPlaybackStart
            if inFlight.projectOpenTraceContext == nil {
                inFlight.projectOpenTraceContext = projectOpenTraceContext
            }
            nleMultisourceCompositionInFlightRequest = inFlight
            if inFlight.startsPlaybackWhenReady {
                pendingNLEMultisourcePlaybackGeneration = inFlight.generation
                pendingNLEMultisourcePlaybackPreservesSelection =
                    pendingNLEMultisourcePlaybackPreservesSelection
                    || inFlight.preservingSelectionForEditingOnPlaybackStart
            }
            logAutomation(
                "nle_multisource_composition_rebuild_request_coalesced",
                fields: fieldsWithProjectOpenTrace([
                    "reason": .string(reason),
                    "coalesced_into_reason": .string(inFlight.reason),
                    "generation": .int(inFlight.generation),
                    "clip_count": .int(clips.count),
                    "cache_key": .string(compositionCacheKey),
                    "previous_target_frame": .int(previousTargetFrame),
                    "target_frame": .int(targetFrame),
                    "starts_playback_when_ready": .bool(inFlight.startsPlaybackWhenReady),
                    "preserves_selection": .bool(inFlight.preservingSelectionForEditingOnPlaybackStart),
                    "preserves_existing_speech_ranges": .bool(inFlight.preservesExistingSpeechRanges),
                    "status": .string("pending")
                ], context: inFlight.projectOpenTraceContext)
            )
            return
        }

        nleMultisourceCompositionGeneration += 1
        let generation = nleMultisourceCompositionGeneration
        // Capture the project-switch token so a completion that lands after the
        // user has switched to a different project publishes nothing (C1).
        let rebuildProjectSwitchGeneration = projectSwitchGeneration
        // Cancel + terminally diagnose the previous-project / previous-edit
        // composition work this rebuild supersedes, releasing its task, pending
        // playback and readiness observation before we arm the new generation
        // (C1: exactly one terminal diagnostic per superseded build). Done before
        // the new pending-playback/in-flight refs are set below so we never clear
        // this rebuild's own state.
        cancelInFlightNLEMultisourceComposition(
            reason: reason,
            superseding: "player_rebuild",
            supersedingGeneration: generation
        )
        if startsPlaybackWhenReady {
            pendingNLEMultisourcePlaybackGeneration = generation
            pendingNLEMultisourcePlaybackPreservesSelection = preservingSelectionForEditingOnPlaybackStart
        } else {
            pendingNLEMultisourcePlaybackGeneration = nil
            pendingNLEMultisourcePlaybackPreservesSelection = false
        }
        let runtimeAssets = nleRuntimeAssetByClipID
        let runtimeSourceURLs = Dictionary(
            uniqueKeysWithValues: clips.compactMap { clip -> (String, URL)? in
                guard let sourceURL = resolvedFileBackedRuntimeURL(for: clip) else { return nil }
                return (clip.id, sourceURL)
            }
        )
        let videoClips = clips.filter { $0.kind == .video && $0.timelineEndFrame > $0.timelineStartFrame }
        let timelineTrackCount = Set(
            videoClips.map { "\($0.timelineTrackType)|\($0.timelineTrackOrder)|\($0.timelineTrackID)" }
        ).count
        let startedAt = ProcessInfo.processInfo.systemUptime
        // The previous build was already cancelled + terminally diagnosed above
        // (cancelInFlightNLEMultisourceComposition); arm the new in-flight request.
        nleMultisourceCompositionInFlightRequest = NLEMultisourceCompositionInFlightRequest(
            generation: generation,
            cacheKey: compositionCacheKey,
            reason: reason,
            targetFrame: targetFrame,
            preservesExistingSpeechRanges: preservesExistingSpeechRanges,
            preservesExistingWaveform: preservesExistingWaveform,
            startsPlaybackWhenReady: startsPlaybackWhenReady,
            preservingSelectionForEditingOnPlaybackStart: preservingSelectionForEditingOnPlaybackStart,
            projectOpenTraceContext: projectOpenTraceContext
        )
        beginNLEMultisourceWaveformPlaceholder(reason: reason, clipCount: clips.count)
        logAutomation(
            "nle_multisource_composition_rebuild_started",
            fields: fieldsWithProjectOpenTrace([
                "reason": .string(reason),
                "generation": .int(generation),
                "clip_count": .int(clips.count),
                "target_frame": .int(targetFrame),
                "status": .string("started")
            ], context: projectOpenTraceContext)
        )
        let detachedBuildInput = NLEMultisourceDetachedBuildInput(
            clips: clips,
            runtimeAssets: runtimeAssets,
            runtimeSourceURLs: runtimeSourceURLs,
            timelineFPS: timelineFPS
        )
        nleMultisourceCompositionTask = Task { [weak self] in
            do {
                // Keep every mutable-composition insertion and asset-track
                // load on an explicit detached executor. The outer task stays
                // MainActor-isolated for safe model ownership; cancellation is
                // forwarded to the detached builder.
                let detachedBuildTask = Task.detached(priority: .userInitiated) {
                    let compositionBuildStartedAt = ProcessInfo.processInfo.systemUptime
                    let composition = try await NLEMultisourceCompositionBuilder.build(
                        clips: detachedBuildInput.clips,
                        assetForClip: { clip in
                            if let asset = detachedBuildInput.runtimeAssets[clip.id] {
                                return asset
                            }
                            guard let sourceURL = clip.sourceURL else {
                                throw NLEMultisourceRuntimeAssetError.missingRuntimeAsset(clip.id)
                            }
                            return AVURLAsset(
                                url: detachedBuildInput.runtimeSourceURLs[clip.id] ?? sourceURL
                            )
                        },
                        timelineFPS: detachedBuildInput.timelineFPS
                    )
                    let duration = try await composition.load(.duration)
                    let compositionVideoTracks = try await composition.loadTracks(withMediaType: .video)
                    let compositionVideoSegmentCount = compositionVideoTracks.reduce(0) { count, track in
                        count + track.segments.count
                    }
                    return NLEMultisourceDetachedBuildProduct(
                        composition: composition,
                        duration: duration,
                        videoTrackCount: compositionVideoTracks.count,
                        videoSegmentCount: compositionVideoSegmentCount,
                        elapsedMilliseconds: nleMulticlipOperationElapsedMilliseconds(
                            since: compositionBuildStartedAt
                        )
                    )
                }
                let buildProduct = try await withTaskCancellationHandler {
                    try await detachedBuildTask.value
                } onCancel: {
                    detachedBuildTask.cancel()
                }
                let composition = buildProduct.composition
                let duration = buildProduct.duration
                let compositionVideoTrackCount = buildProduct.videoTrackCount
                let compositionVideoSegmentCount = buildProduct.videoSegmentCount
                let compositionBuildElapsedMS = buildProduct.elapsedMilliseconds
                await MainActor.run {
                    guard let self else { return }
                    guard self.projectSwitchGeneration == rebuildProjectSwitchGeneration else {
                        // C4 terminal-once: if this generation was already
                        // superseded (its `superseded` terminal fired), stay
                        // silent — but always clean up its refs.
                        if self.recordNLEMultisourceBuildTerminal(generation) {
                            self.logAutomation(
                                "nle_multisource_composition_rebuild_stale",
                                fields: self.fieldsWithProjectOpenTrace([
                                    "reason": .string(reason),
                                    "generation": .int(generation),
                                    "current_generation": .int(self.nleMultisourceCompositionGeneration),
                                    "project_switch_generation": .int(rebuildProjectSwitchGeneration),
                                    "current_project_switch_generation": .int(self.projectSwitchGeneration),
                                    "clip_count": .int(clips.count),
                                    "status": .string("stale_project_result_ignored")
                                ], context: projectOpenTraceContext)
                            )
                        }
                        // C6: generation-safe cleanup of every ref this stale
                        // result owns — pending playback and the in-flight request
                        // — so a superseded completion leaves nothing dangling.
                        self.clearPendingNLEMultisourcePlaybackRequest(generation: generation)
                        self.clearNLEMultisourceCompositionInFlightRequest(generation: generation)
                        return
                    }
                    guard self.nleMultisourceCompositionGeneration == generation else {
                        if self.recordNLEMultisourceBuildTerminal(generation) {
                            self.logAutomation(
                                "nle_multisource_composition_rebuild_stale",
                                fields: self.fieldsWithProjectOpenTrace([
                                    "reason": .string(reason),
                                    "generation": .int(generation),
                                    "current_generation": .int(self.nleMultisourceCompositionGeneration),
                                    "clip_count": .int(clips.count),
                                    "status": .string("stale_result_ignored")
                                ], context: projectOpenTraceContext)
                            )
                        }
                        // C6: generation-safe cleanup of every ref this stale
                        // result owns — pending playback and the in-flight request
                        // — so a superseded completion leaves nothing dangling.
                        self.clearPendingNLEMultisourcePlaybackRequest(generation: generation)
                        self.clearNLEMultisourceCompositionInFlightRequest(generation: generation)
                        return
                    }
                    let request = self.nleMultisourceCompositionInFlightRequest?.generation == generation
                        ? self.nleMultisourceCompositionInFlightRequest
                        : nil
                    let completionReason = request?.reason ?? reason
                    let completionTargetFrame = request?.targetFrame ?? targetFrame
                    let completionStartsPlaybackWhenReady = request?.startsPlaybackWhenReady ?? startsPlaybackWhenReady
                    let completionPreservesExistingSpeechRanges =
                        request?.preservesExistingSpeechRanges ?? preservesExistingSpeechRanges
                    let completionPreservesExistingWaveform =
                        request?.preservesExistingWaveform ?? preservesExistingWaveform
                    let completionProjectOpenTraceContext =
                        request?.projectOpenTraceContext ?? projectOpenTraceContext
                    let mainActorApplyStartedAt = ProcessInfo.processInfo.systemUptime
                    let playerApplyStartedAt = ProcessInfo.processInfo.systemUptime
                    self.prepareLoadedMediaPlayer(for: composition)
                    let playerApplyElapsedMS = nleMulticlipOperationElapsedMilliseconds(
                        since: playerApplyStartedAt
                    )
                    let waveformCacheKey = compositionCacheKey
                    let exportDisplayName = self.nleMultisourceExportDisplayName(clipCount: clips.count)
                    let exportSourceID = Self.nleMultisourceExportSourceID(
                        clips: clips,
                        generation: generation
                    )
                    self.loadedMediaRuntimeOverrides = LoadedMediaRuntimeOverrides(
                        exportSource: .runtimeAsset(
                            BurnedSubtitleVideoExportRuntimeAsset(
                                sourceID: exportSourceID,
                                displayName: exportDisplayName,
                                asset: composition
                            )
                        ),
                        waveformSourceID: "nle_multisource_composition",
                        waveformCacheKey: waveformCacheKey
                    )
                    if self.videoState.totalFrames <= 0, self.nleTimelineTotalFrames > 0 {
                        self.refreshNLETimelinePresentation(
                            focusFrame: completionTargetFrame,
                            sourceName: exportDisplayName,
                            resolution: clips.first?.sourceSize ?? self.videoState.resolution,
                            details: self.videoState.details,
                            sourceTimecode: self.videoState.sourceTimecode
                        )
                    }
                    let completionTotalFrames = max(self.videoState.totalFrames, self.nleTimelineTotalFrames)
                    let effectiveCompletionFrame = completionStartsPlaybackWhenReady
                        ? self.videoState.currentFrame
                        : completionTargetFrame
                    let clampedFrame = FrameClockSync.clampedFrame(
                        effectiveCompletionFrame,
                        totalFrames: completionTotalFrames
                    )
                    let seekStartedAt = ProcessInfo.processInfo.systemUptime
                    self.seek(toFrame: clampedFrame, exact: true, clearsSelection: false)
                    let seekElapsedMS = nleMulticlipOperationElapsedMilliseconds(since: seekStartedAt)
                    let waveformReloadStartedAt = ProcessInfo.processInfo.systemUptime
                    self.reloadWaveformAndSpeechRegionsForNLEMultisourceComposition(
                        reason: completionReason,
                        cacheKey: waveformCacheKey,
                        assetOverride: composition,
                        preservesExistingSpeechRanges: completionPreservesExistingSpeechRanges,
                        preservesExistingWaveform: completionPreservesExistingWaveform
                    )
                    let waveformReloadScheduleElapsedMS = nleMulticlipOperationElapsedMilliseconds(
                        since: waveformReloadStartedAt
                    )
                    if completionStartsPlaybackWhenReady, self.player != nil {
                        self.startPlaybackAfterNLEMultisourceRebuild(
                            preservingSelectionForEditing: self.pendingNLEMultisourcePlaybackPreservesSelection
                        )
                    }
                    self.clearPendingNLEMultisourcePlaybackRequest(generation: generation)
                    self.clearNLEMultisourceCompositionInFlightRequest(generation: generation)
                    self.nleMultisourceCompositionTask = nil
                    let mainActorApplyElapsedMS = nleMulticlipOperationElapsedMilliseconds(
                        since: mainActorApplyStartedAt
                    )
                    // C4 terminal-once: this generation's authoritative terminal
                    // is `ok`; record it so a later supersede cannot emit a second
                    // terminal for the same generation. A superseded generation
                    // can never reach here (both generation guards passed).
                    _ = self.recordNLEMultisourceBuildTerminal(generation)
                    self.logAutomation(
                        "nle_multisource_composition_rebuild_completed",
                        fields: self.fieldsWithProjectOpenTrace([
                            "reason": .string(completionReason),
                            "generation": .int(generation),
                            "clip_count": .int(clips.count),
                            "timeline_track_count": .int(timelineTrackCount),
                            "composition_video_track_count": .int(compositionVideoTrackCount),
                            "composition_video_segment_count": .int(compositionVideoSegmentCount),
                            "target_frame": .int(clampedFrame),
                            "duration_sec": .double(
                                FrameTimeQuantizer.seconds(from: duration)
                            ),
                            "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: startedAt)),
                            "composition_rebuild_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: startedAt)),
                            "composition_build_elapsed_ms": .int(compositionBuildElapsedMS),
                            "main_actor_apply_elapsed_ms": .int(mainActorApplyElapsedMS),
                            "player_apply_elapsed_ms": .int(playerApplyElapsedMS),
                            "seek_apply_elapsed_ms": .int(seekElapsedMS),
                            "waveform_reload_schedule_elapsed_ms": .int(waveformReloadScheduleElapsedMS),
                            "is_player_ready": .bool(Self.nlePlayerIsReady(self.player?.currentItem?.status)),
                            "item_status": .string(Self.nlePlayerItemStatus(self.player?.currentItem?.status)),
                            "starts_playback_when_ready": .bool(completionStartsPlaybackWhenReady),
                            "status": .string("ok")
                        ], context: completionProjectOpenTraceContext)
                    )
                    self.logNLEMultisourcePlayerReadyWhenAvailable(
                        generation: generation,
                        reason: completionReason,
                        clipCount: clips.count,
                        targetFrame: clampedFrame,
                        projectOpenTraceContext: completionProjectOpenTraceContext
                    )
                }
            } catch {
                await MainActor.run {
                    guard let self,
                          self.nleMultisourceCompositionGeneration == generation else {
                        return
                    }
                    // C4 terminal-once: a build cancelled by a project switch (or
                    // any supersede) already emitted its single `superseded`
                    // terminal — its thrown CancellationError must NOT add a second
                    // `rebuild_failed` terminal. A genuine build error (first
                    // terminal for this generation) still logs. Cleanup always runs.
                    if self.recordNLEMultisourceBuildTerminal(generation) {
                        self.logAutomation(
                            "nle_multisource_composition_rebuild_failed",
                            fields: self.fieldsWithProjectOpenTrace([
                                "reason": .string(reason),
                                "generation": .int(generation),
                                "clip_count": .int(clips.count),
                                "cancelled": .bool((error as? CancellationError) != nil),
                                "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: startedAt)),
                                "composition_rebuild_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: startedAt)),
                                "error": .string(error.localizedDescription),
                                "status": .string("error")
                            ], context: projectOpenTraceContext)
                        )
                    }
                    self.clearPendingNLEMultisourcePlaybackRequest(generation: generation)
                    self.clearNLEMultisourceCompositionInFlightRequest(generation: generation)
                    self.nleMultisourceCompositionTask = nil
                }
            }
        }
    }

    func logNLEMultisourcePlayerReadyWhenAvailable(
        generation: Int,
        reason: String,
        clipCount: Int,
        targetFrame: Int,
        projectOpenTraceContext: ProjectOpenTraceContext?
    ) {
        guard let item = player?.currentItem else { return }

        func logReadiness(itemStatus: String, attempt: Int, status: String) {
            logAutomation(
                "nle_multisource_player_ready",
                fields: fieldsWithProjectOpenTrace([
                    "reason": .string(reason),
                    "generation": .int(generation),
                    "clip_count": .int(clipCount),
                    "target_frame": .int(targetFrame),
                    "is_player_ready": .bool(itemStatus == "ready_to_play"),
                    "player_ready": .bool(itemStatus == "ready_to_play"),
                    "item_status": .string(itemStatus),
                    "time_control_status": .string(Self.nlePlayerTimeControlStatus(player?.timeControlStatus)),
                    "reason_for_waiting": .string(player?.reasonForWaitingToPlay?.rawValue ?? "none"),
                    "ready_probe_attempt": .int(attempt),
                    "status": .string(status)
                ], context: projectOpenTraceContext)
            )
        }

        let initialStatus = Self.nlePlayerItemStatus(item.status)
        if initialStatus != "unknown" {
            logReadiness(
                itemStatus: initialStatus,
                attempt: 0,
                status: initialStatus == "ready_to_play" ? "ready" : "not_ready"
            )
            return
        }

        // C7: observe the real `currentItem.status` milestone via KVO (async
        // bridge) up to a bounded 45-second window, instead of a 1-second poll
        // that logged a premature "timeout". A 21+ second ready is recorded as a
        // terminal `ready`; only a genuine timeout or a supersede/cancel ends it.
        let startUptime = ProcessInfo.processInfo.systemUptime
        let timeoutSeconds = Self.nlePlayerReadinessObservationTimeoutSeconds
        nleMultisourceReadinessObservationTask?.cancel()
        nleMultisourceReadinessObservationTask = Task { @MainActor [weak self, weak item] in
            guard let item else { return }
            let terminalStatus = await Self.observeNLEItemStatusUntilTerminal(
                item,
                timeoutSeconds: timeoutSeconds
            )
            guard !Task.isCancelled,
                  let self,
                  self.nleMultisourceCompositionGeneration == generation,
                  self.player?.currentItem === item else {
                return
            }
            let elapsedMS = Int(
                max(0, ProcessInfo.processInfo.systemUptime - startUptime) * 1000
            )
            // C4 snapshot: the readiness verdict is the OBSERVED terminal from
            // the bounded window, not a live re-read of `item.status`. Reading the
            // live status separately (`live_item_status`) keeps a timeout that
            // coincides with the item racing to ready *after* the window from
            // being logged as a false `ready` — the two are recorded distinctly.
            let observedStatus: String
            let observedItemStatus: String
            switch terminalStatus {
            case .readyToPlay?:
                observedStatus = "ready"
                observedItemStatus = "ready_to_play"
            case .failed?:
                observedStatus = "failed"
                observedItemStatus = "failed"
            default:
                observedStatus = "timeout"
                observedItemStatus = "unknown"
            }
            let liveItemStatus = Self.nlePlayerItemStatus(item.status)
            self.logAutomation(
                "nle_multisource_player_ready",
                fields: self.fieldsWithProjectOpenTrace([
                    "reason": .string(reason),
                    "generation": .int(generation),
                    "clip_count": .int(clipCount),
                    "target_frame": .int(targetFrame),
                    "is_player_ready": .bool(terminalStatus == .readyToPlay),
                    "player_ready": .bool(terminalStatus == .readyToPlay),
                    "item_status": .string(observedItemStatus),
                    "live_item_status": .string(liveItemStatus),
                    "time_control_status": .string(Self.nlePlayerTimeControlStatus(self.player?.timeControlStatus)),
                    "reason_for_waiting": .string(self.player?.reasonForWaitingToPlay?.rawValue ?? "none"),
                    "observation": .string("status_kvo"),
                    "observation_timeout_seconds": .double(timeoutSeconds),
                    "ready_elapsed_ms": .int(elapsedMS),
                    "status": .string(observedStatus)
                ], context: projectOpenTraceContext)
            )
            self.nleMultisourceReadinessObservationTask = nil
        }
    }

    func isNLEMultisourceCompositionReady(cacheKey: String) -> Bool {
        guard player != nil,
              loadedMediaRuntimeOverrides?.waveformSourceID == "nle_multisource_composition",
              loadedMediaRuntimeOverrides?.waveformCacheKey == cacheKey,
              case .runtimeAsset = loadedMediaRuntimeOverrides?.exportSource else {
            return false
        }
        return true
    }

    func clearPendingNLEMultisourcePlaybackRequest(generation: Int) {
        guard pendingNLEMultisourcePlaybackGeneration == generation else { return }
        pendingNLEMultisourcePlaybackGeneration = nil
        pendingNLEMultisourcePlaybackPreservesSelection = false
    }

    func clearNLEMultisourceCompositionInFlightRequest(generation: Int) {
        guard nleMultisourceCompositionInFlightRequest?.generation == generation else { return }
        nleMultisourceCompositionInFlightRequest = nil
    }

    func startPlaybackAfterNLEMultisourceRebuild(preservingSelectionForEditing: Bool) {
        guard player != nil, !isPlaying else { return }
        let selectedBeforeToggle = selectedSubtitleID
        let scrubPreviewWasActive = activeTimelineScrubPreviewFrame != nil
        activeTimelineScrubPreviewFrame = nil
        if !preservingSelectionForEditing {
            selectedSubtitleID = nil
        }
        playbackEditingSessionSelectionFollowActive = preservingSelectionForEditing
        let postSTTStartup = isPostSTTPlaybackPublishThrottleActive
        playbackController.play(
            emitsStartupDiagnostic: !postSTTStartup,
            startsImmediately: postSTTStartup
        )
        setPlaybackActive(true)
        logAutomation(
            "video_playback_toggled",
            fields: [
                "is_playing": .bool(isPlaying),
                "playback_toggle_context": .string(
                    preservingSelectionForEditing ? "subtitle_editing" : "normal"
                ),
                "preserved_editing_session": .bool(preservingSelectionForEditing),
                "cleared_stale_scrub_preview": .bool(scrubPreviewWasActive),
                "selected_before_toggle_id": .string(selectedBeforeToggle?.uuidString ?? ""),
                "selected_after_toggle_id": .string(selectedSubtitleID?.uuidString ?? ""),
                "active_subtitle_sync_source": .string("PlaybackSubtitleSync"),
                "deferred_nle_player_rebuild": .bool(true)
            ]
        )
    }

    func nleMultisourceExportDisplayName(clipCount: Int) -> String {
        let sourceName = videoState.sourceName.trimmingCharacters(in: .whitespacesAndNewlines)
        return sourceName.isEmpty ? "\(clipCount) clips" : sourceName
    }

    nonisolated static func nleMultisourceWaveformCacheKey(
        clips: [AISSProjectMappedClip],
        timelineFPS: Double
    ) -> String {
        let normalizedTimelineFPS = FrameClockSync.normalizeFPS(timelineFPS)
        let clipSignature = clips
            .filter { $0.kind == .video && $0.timelineEndFrame > $0.timelineStartFrame }
            .sorted { lhs, rhs in
                if lhs.timelineTrackOrder == rhs.timelineTrackOrder {
                    if lhs.timelineStartFrame == rhs.timelineStartFrame {
                        return lhs.order < rhs.order
                    }
                    return lhs.timelineStartFrame < rhs.timelineStartFrame
                }
                return lhs.timelineTrackOrder < rhs.timelineTrackOrder
            }
            .map(Self.nleMultisourceWaveformCacheComponent)
            .joined(separator: "|")
        return [
            "nle",
            "v2",
            "timeline_fps=\(Self.cacheInteger(normalizedTimelineFPS, scale: 1_000))",
            clipSignature.isEmpty ? "empty" : clipSignature
        ].joined(separator: "|")
    }

    private nonisolated static func nleMultisourceWaveformCacheComponent(
        for clip: AISSProjectMappedClip
    ) -> String {
        [
            "id=\(Self.cacheEscaped(clip.id))",
            "kind=\(clip.kind.rawValue)",
            "track=\(Self.cacheEscaped(clip.timelineTrackID)):\(Self.cacheEscaped(clip.timelineTrackType)):\(clip.timelineTrackOrder)",
            "order=\(clip.order)",
            "timeline=\(clip.timelineStartFrame)-\(clip.timelineEndFrame)",
            "timeline_time_ms=\(Self.cacheInteger(clip.timelineStart, scale: 1_000))-\(Self.cacheInteger(clip.timelineEnd, scale: 1_000))",
            "source=\(clip.sourceStartFrame)-\(clip.sourceEndFrame)-\(clip.sourceMediaFrameCount)",
            "source_frame_count=\(clip.sourceFrameCount)",
            "source_time_ms=\(Self.cacheInteger(clip.sourceStart, scale: 1_000))-\(Self.cacheInteger(clip.sourceEnd, scale: 1_000))",
            "source_duration_ms=\(Self.cacheInteger(clip.sourceMediaDuration, scale: 1_000))",
            "source_fps=\(Self.cacheInteger(FrameClockSync.normalizeFPS(clip.fps), scale: 1_000))",
            "source_size=\(Self.cacheSizeComponent(clip.sourceSize))",
            "media=\(Self.cacheMediaIdentity(for: clip))"
        ].joined(separator: ";")
    }

    private nonisolated static func cacheMediaIdentity(for clip: AISSProjectMappedClip) -> String {
        guard let sourceURL = clip.sourceURL else {
            return [
                "nil",
                Self.cacheEscaped(clip.displayName),
                "\(clip.sourceMediaFrameCount)",
                "\(Self.cacheInteger(clip.sourceMediaDuration, scale: 1_000))"
            ].joined(separator: ":")
        }
        let fileURL = sourceURL.standardizedFileURL
        let resourceValues = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        let fileSize = resourceValues?.fileSize ?? 0
        let modifiedAt = Int((resourceValues?.contentModificationDate?.timeIntervalSince1970 ?? 0).rounded())
        return [
            "file",
            Self.cacheEscaped(fileURL.path),
            "\(fileSize)",
            "\(modifiedAt)"
        ].joined(separator: ":")
    }

    private nonisolated static func cacheSizeComponent(_ size: CGSize?) -> String {
        guard let size else { return "nil" }
        return "\(Self.cacheInteger(Double(size.width), scale: 1))x\(Self.cacheInteger(Double(size.height), scale: 1))"
    }

    private nonisolated static func cacheInteger(_ value: Double, scale: Double) -> Int {
        guard value.isFinite else { return 0 }
        return Int((value * scale).rounded())
    }

    private nonisolated static func cacheEscaped(_ value: String) -> String {
        value
            .replacingOccurrences(of: "%", with: "%25")
            .replacingOccurrences(of: "|", with: "%7C")
            .replacingOccurrences(of: ";", with: "%3B")
            .replacingOccurrences(of: ":", with: "%3A")
            .replacingOccurrences(of: "\n", with: "%0A")
    }

    static func nleMultisourceExportSourceID(
        clips: [AISSProjectMappedClip],
        generation: Int
    ) -> String {
        let clipSignature = clips.map { clip in
            [
                clip.id,
                "\(clip.timelineStartFrame)-\(clip.timelineEndFrame)",
                "\(clip.sourceStartFrame)-\(clip.sourceEndFrame)",
                "\(clip.sourceMediaFrameCount)"
            ].joined(separator: ":")
        }
        .joined(separator: "|")
        return "nle_multisource_export:g\(generation):\(clipSignature)"
    }
}

private enum NLEMultisourceRuntimeAssetError: Error {
    case missingRuntimeAsset(String)
}

nonisolated func nleMulticlipOperationElapsedMilliseconds(since startedAt: TimeInterval) -> Int {
    max(0, Int(((ProcessInfo.processInfo.systemUptime - startedAt) * 1_000).rounded()))
}

extension ContentViewModel.NLELoadedMediaTimelineSource {
    var sourceURL: URL? {
        switch self {
        case .file(let url):
            return url
        case .photoLibrary(let identifier):
            // DEX-184: put the PHAsset localIdentifier in the URL *path* (after
            // `ph:///`, empty authority), never the authority/host, because iOS
            // 16+ case-folds URL hosts and the identifier is a case-sensitive
            // uppercase UUID (e.g. `C44AF739-.../L0/001`). `.alphanumerics`
            // percent-encodes the `/` and `-` so the whole opaque identifier
            // survives as one path token and round-trips byte-for-byte.
            let encoded = identifier.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? identifier
            return URL(string: "ph:///\(encoded)")
        }
    }
}
