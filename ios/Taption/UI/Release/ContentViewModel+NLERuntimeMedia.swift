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

    nonisolated static func nleRuntimeSourceKey(for url: URL) -> String {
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

    nonisolated static func replacingClipSourceURL(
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

    /// rev431 atomic G — relocates ONE stale app-container `/Documents/` clip
    /// source URL onto the current container's Documents file, reusing the shared
    /// project-browser resolver. Returns the healed URL only when the source is a
    /// file URL that is absent as-stored but whose exact Documents-relative file
    /// exists now; returns `nil` (no heal) for a still-valid source, or a
    /// Photos/external/Library/Caches/ambiguous/absent source (fail closed).
    func relocatedStaleApplicationContainerDocumentsURL(for sourceURL: URL) -> URL? {
        guard sourceURL.isFileURL else { return nil }
        let standardized = sourceURL.standardizedFileURL
        // A source that still resolves as stored needs no relocation.
        if FileManager.default.fileExists(atPath: standardized.path) { return nil }
        guard let relocatedPath = ProjectBrowserVideoPathResolver
            .relocatedApplicationContainerDocumentsPath(
                forStaleAbsolutePath: standardized.path
            ) else {
            return nil
        }
        return URL(fileURLWithPath: relocatedPath)
    }

    /// rev431 atomic G — coherently heals every timeline clip whose stored source
    /// is a stale app-container `/Documents/` absolute path onto the current
    /// container's Documents file. Each unique source is resolved exactly once and
    /// EVERY clip sharing it (plus the primary media the caller derives from
    /// `clips.first`) is rewritten to the SAME relocated URL, so a same-source
    /// split stays one coherent single-source identity for the direct-source
    /// playback route. Non-relocatable sources are left untouched (fail closed).
    func healingStaleApplicationContainerDocumentsClips(
        _ clips: [AISSProjectMappedClip]
    ) -> [AISSProjectMappedClip] {
        let result = Self.healingStaleApplicationContainerDocumentsClips(clips) { [weak self] sourceURL in
            self?.relocatedStaleApplicationContainerDocumentsURL(for: sourceURL)
        }
        guard result.healedClipCount > 0 else { return clips }
        logAutomation(
            "nle_project_open_media_relocated",
            fields: fieldsWithProjectOpenTrace([
                "clip_count": .int(clips.count),
                "healed_clip_count": .int(result.healedClipCount),
                "resolved_unique_source_count": .int(result.resolvedSourceCount),
                "relocated_unique_source_count": .int(result.relocatedSourceCount),
                "status": .string("ok")
            ], context: currentProjectOpenTraceContext())
        )
        return result.clips
    }

    /// Pure, `nonisolated` heal core (device-free testable). Dedups by runtime
    /// source key so `relocate` runs EXACTLY once per unique source, memoizing both
    /// hits and misses, then rewrites every clip sharing a relocated source via the
    /// shared `replacingClipSourceURL`. Returns the healed clips plus the
    /// unique-source resolution/relocation counts.
    nonisolated static func healingStaleApplicationContainerDocumentsClips(
        _ clips: [AISSProjectMappedClip],
        relocate: (URL) -> URL?
    ) -> (
        clips: [AISSProjectMappedClip],
        healedClipCount: Int,
        resolvedSourceCount: Int,
        relocatedSourceCount: Int
    ) {
        var relocatedByKey: [String: URL] = [:]
        var resolvedKeys: Set<String> = []
        func relocation(for sourceURL: URL) -> URL? {
            let key = nleRuntimeSourceKey(for: sourceURL)
            if resolvedKeys.contains(key) { return relocatedByKey[key] }
            resolvedKeys.insert(key)
            if let relocated = relocate(sourceURL) {
                relocatedByKey[key] = relocated
                return relocated
            }
            return nil
        }
        var healedClipCount = 0
        let healed = clips.map { clip -> AISSProjectMappedClip in
            guard let sourceURL = clip.sourceURL,
                  sourceURL.isFileURL,
                  let relocated = relocation(for: sourceURL),
                  nleRuntimeSourceKey(for: relocated) != nleRuntimeSourceKey(for: sourceURL) else {
                return clip
            }
            healedClipCount += 1
            return replacingClipSourceURL(clip, with: relocated)
        }
        return (healed, healedClipCount, resolvedKeys.count, relocatedByKey.count)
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
                    "is_player_ready": .bool(player != nil),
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
        directProjectOpenPlayerPreparationTask?.cancel()
        directProjectOpenPlayerPreparationTask = nil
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
        nleMultisourceCompositionTask?.cancel()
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
                    guard self.nleMultisourceCompositionGeneration == generation else {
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
                            "is_player_ready": .bool(self.player != nil),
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
                    self.logAutomation(
                        "nle_multisource_composition_rebuild_failed",
                        fields: self.fieldsWithProjectOpenTrace([
                            "reason": .string(reason),
                            "generation": .int(generation),
                            "clip_count": .int(clips.count),
                            "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: startedAt)),
                            "composition_rebuild_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: startedAt)),
                            "error": .string(error.localizedDescription),
                            "status": .string("error")
                        ], context: projectOpenTraceContext)
                    )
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
                    "is_player_ready": .bool(player != nil),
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

        Task { @MainActor [weak self, weak item] in
            for attempt in 1...10 {
                try? await Task.sleep(nanoseconds: 100_000_000)
                guard let self,
                      let item,
                      self.nleMultisourceCompositionGeneration == generation,
                      self.player?.currentItem === item else {
                    return
                }
                let itemStatus = Self.nlePlayerItemStatus(item.status)
                if itemStatus != "unknown" {
                    self.logAutomation(
                        "nle_multisource_player_ready",
                        fields: self.fieldsWithProjectOpenTrace([
                            "reason": .string(reason),
                            "generation": .int(generation),
                            "clip_count": .int(clipCount),
                            "target_frame": .int(targetFrame),
                            "is_player_ready": .bool(self.player != nil),
                            "player_ready": .bool(itemStatus == "ready_to_play"),
                            "item_status": .string(itemStatus),
                            "time_control_status": .string(Self.nlePlayerTimeControlStatus(self.player?.timeControlStatus)),
                            "reason_for_waiting": .string(self.player?.reasonForWaitingToPlay?.rawValue ?? "none"),
                            "ready_probe_attempt": .int(attempt),
                            "status": .string(itemStatus == "ready_to_play" ? "ready" : "not_ready")
                        ], context: projectOpenTraceContext)
                    )
                    return
                }
            }

            guard let self,
                  let item,
                  self.nleMultisourceCompositionGeneration == generation,
                  self.player?.currentItem === item else {
                return
            }
            let itemStatus = Self.nlePlayerItemStatus(item.status)
            self.logAutomation(
                "nle_multisource_player_ready",
                fields: self.fieldsWithProjectOpenTrace([
                    "reason": .string(reason),
                    "generation": .int(generation),
                    "clip_count": .int(clipCount),
                    "target_frame": .int(targetFrame),
                    "is_player_ready": .bool(self.player != nil),
                    "player_ready": .bool(itemStatus == "ready_to_play"),
                    "item_status": .string(itemStatus),
                    "time_control_status": .string(Self.nlePlayerTimeControlStatus(self.player?.timeControlStatus)),
                    "reason_for_waiting": .string(self.player?.reasonForWaitingToPlay?.rawValue ?? "none"),
                    "ready_probe_attempt": .int(10),
                    "status": .string("timeout")
                ], context: projectOpenTraceContext)
            )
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

    /// Outcome of `finalizeNLEClipSplitMedia`, so a caller (e.g. the progressive
    /// clip-analysis batch) can log the media decision without recomputing the
    /// classifier signatures.
    struct NLEClipSplitMediaOutcome {
        /// The zero-rebuild / zero-recompute route ran (no AVComposition/player
        /// rebuild, no waveform reload). When `false`, the existing composition
        /// rebuild was scheduled instead.
        let tookZeroRebuildRoute: Bool
        /// The edit emitted byte-identical media (proven-pure split signature).
        let mediaOutputUnchanged: Bool
        /// The updated timeline is a single direct-loaded-source identity.
        let singleLoadedSourceIdentity: Bool
    }

    /// Media finalize for a manual clip split (or a batch of pure splits).
    ///
    /// rev430 pure split direct-source zero-composition route. A pure split of a
    /// single loaded source inserts a cut boundary only: every source sample, the
    /// timeline duration and the playback output stay byte-identical, and the
    /// waveform peaks are unchanged. When the updated timeline is still a single
    /// direct-loaded-source identity, the direct player/`currentItem`, the resident
    /// waveform peaks/cache and any in-flight waveform load already serve the split
    /// timeline exactly, so this must NOT rebuild the AVComposition or player, must
    /// NOT cancel/restart or re-request waveform extraction, must NOT re-decode peaks,
    /// and must NOT re-key any waveform cache (the cut position never enters cache
    /// identity). The only media step is the exact seek to the cut.
    ///
    /// Fail closed: the zero-rebuild route runs ONLY when BOTH the edit is proven
    /// media-identical (`nleMediaOutputUnchanged`) AND the updated timeline is a pure
    /// single-loaded-source identity (`nleTimelineOutputMatchesSingleLoadedSource`,
    /// which requires one video track, one `sourceInstanceID`, one canonical source
    /// URL, uniform fps and a gapless `0...mediaFrameCount` cover). Any trim, reorder,
    /// gap, overlap, multi-source or different-instance timeline keeps the existing
    /// composition/player/waveform rebuild contract.
    @discardableResult
    func finalizeNLEClipSplitMedia(
        previousClips: [AISSProjectMappedClip],
        updatedClips: [AISSProjectMappedClip],
        focusFrame: Int?,
        reason: String
    ) -> NLEClipSplitMediaOutcome {
        let timelineFPS = nleTimelinePrimaryFPS

        // Exact seek to the cut first. This matches the pre-rev430 split contract
        // (which seeked before scheduling any rebuild), is idempotent for the
        // composition path, and is the ONLY media step the zero-rebuild route runs.
        if let focusFrame {
            let clampedFrame = FrameClockSync.clampedFrame(
                focusFrame,
                totalFrames: max(videoState.totalFrames, nleTimelineTotalFrames)
            )
            seek(toFrame: clampedFrame, exact: true, clearsSelection: false)
        }

        let mediaOutputUnchanged = Self.nleMediaOutputUnchanged(
            previousClips: previousClips,
            updatedClips: updatedClips,
            timelineFPS: timelineFPS
        )
        let singleLoadedSourceIdentity = Self.nleTimelineOutputMatchesSingleLoadedSource(
            clips: updatedClips
        )
        guard mediaOutputUnchanged, singleLoadedSourceIdentity else {
            // Not a proven-pure single-source split — keep the existing rebuild
            // contract (trim/reorder/gap/overlap/multi-source all land here).
            scheduleNLEMultisourcePlayerRebuild(
                reason: reason,
                focusFrame: focusFrame,
                preservesExistingSpeechRanges: true,
                preservesExistingWaveform: true
            )
            return NLEClipSplitMediaOutcome(
                tookZeroRebuildRoute: false,
                mediaOutputUnchanged: mediaOutputUnchanged,
                singleLoadedSourceIdentity: singleLoadedSourceIdentity
            )
        }

        // Zero-composition / zero-recompute: the direct loaded source already emits
        // byte-identical media, so keep the current player, peaks, cache and any
        // in-flight waveform load untouched — no re-key, no reload. Burned export
        // stays available through the original source (see
        // `burnedSubtitleVideoExportSource`). Log only a digest + length of the
        // resident waveform cache key so a large multi-clip key never floods the log
        // and the cut position never appears in the recorded identity.
        let residentCacheKey = loadedMediaRuntimeOverrides?.waveformCacheKey
        logAutomation(
            "nle_clip_split_media_preserved",
            fields: [
                "reason": .string(reason),
                "clip_count_after": .int(updatedClips.count),
                "pure_same_source_split": .bool(true),
                "single_loaded_source_identity": .bool(true),
                "composition_rebuild_requested": .bool(false),
                "composition_generation": .int(nleMultisourceCompositionGeneration),
                "waveform_reload_requested": .bool(false),
                "waveform_recompute_requested": .bool(false),
                "waveform_request_id_unchanged": .bool(true),
                "waveform_request_id": .string(waveformRequestID.uuidString),
                "waveform_load_task_present": .bool(waveformLoadTask != nil),
                "player_item_asset_identity_unchanged": .bool(true),
                "player_present": .bool(player != nil),
                "resident_peak_count": .int(waveformPeaks.count),
                "resident_cache_level_count": .int(waveformCache.levels.count),
                "waveform_cache_key_digest": .string(Self.nleWaveformCacheKeyDigest(residentCacheKey)),
                "waveform_cache_key_length": .int(residentCacheKey?.count ?? 0),
                "timeline_total_frames": .int(max(videoState.totalFrames, nleTimelineTotalFrames)),
                "status": .string("zero_rebuild_zero_recompute")
            ]
        )
        return NLEClipSplitMediaOutcome(
            tookZeroRebuildRoute: true,
            mediaOutputUnchanged: true,
            singleLoadedSourceIdentity: true
        )
    }

    /// A stable, compact digest of a waveform cache key for diagnostics. The
    /// multisource cache key can grow to hundreds of characters over many clips, so
    /// logging it raw floods the automation log and embeds the cut positions in the
    /// recorded identity; a truncated content hash keeps the log readable and split
    /// invariant.
    nonisolated static func nleWaveformCacheKeyDigest(_ key: String?) -> String {
        guard let key, !key.isEmpty else { return "none" }
        return String(WhisperProgressiveProofAuditPolicy.textHash(key).prefix(16))
    }

    /// True when every timeline clip is a contiguous, in-order, gapless, full-length
    /// slice of the SAME single loaded source — i.e. the timeline emits byte-for-byte
    /// the original loaded file. A pure clip split (cut boundary only) keeps this true,
    /// so burned-subtitle export can use the direct source without an AVComposition.
    /// Any genuine trim/reorder/gap/overlap/multi-source timeline returns `false` and
    /// still requires the composition export override (fail closed).
    var nleTimelineOutputMatchesSingleLoadedSource: Bool {
        Self.nleTimelineOutputMatchesSingleLoadedSource(clips: nleTimelineClips)
    }

    /// Strict rev430 "pure single loaded source identity" classifier. Returns `true`
    /// only when the clips satisfy every condition: exactly one video track; one
    /// non-empty `sourceInstanceID`; one canonical (file-backed) source URL; a uniform
    /// source fps; and a timeline+source walk that is gapless, in-order and contiguous
    /// from `0` and covers the source `0...mediaFrameCount` with no trim. Violating any
    /// one condition returns `false`, which routes callers to the composition path.
    nonisolated static func nleTimelineOutputMatchesSingleLoadedSource(
        clips: [AISSProjectMappedClip]
    ) -> Bool {
        let videoClips = clips
            .filter { $0.kind == .video && $0.timelineEndFrame > $0.timelineStartFrame }
            .sorted { $0.timelineStartFrame < $1.timelineStartFrame }
        // A single untrimmed clip already exports/plays through the direct source, so
        // the zero-composition route is only meaningful once a split produced ≥2 clips.
        guard videoClips.count > 1 else { return false }
        // Exactly one video track.
        let trackKeys = Set(videoClips.map {
            "\($0.timelineTrackID)|\($0.timelineTrackType)|\($0.timelineTrackOrder)"
        })
        guard trackKeys.count == 1 else { return false }
        // One canonical source URL. A metadata-only clip (no URL) has no directly
        // playable source, so it is never a zero-composition identity.
        let sourceKeys = Set(videoClips.map { clip in
            clip.sourceURL.map(Self.nleRuntimeSourceKey(for:)) ?? "__nil_source__"
        })
        guard sourceKeys.count == 1, !sourceKeys.contains("__nil_source__") else {
            return false
        }
        // One per-instance lineage. A re-added copy of the same file mints a fresh
        // `sourceInstanceID`, so two same-URL instances must NOT collapse to identity.
        let instanceIDs = Set(videoClips.map(\.sourceInstanceID))
        guard instanceIDs.count == 1, instanceIDs.first?.isEmpty == false else {
            return false
        }
        // Uniform source fps.
        let fpsKeys = Set(videoClips.map { FrameClockSync.normalizeFPS($0.fps) })
        guard fpsKeys.count == 1 else { return false }
        guard let first = videoClips.first,
              first.timelineStartFrame == 0,
              first.sourceStartFrame == 0 else {
            return false
        }
        var cursorTimeline = 0
        var cursorSource = 0
        for clip in videoClips {
            guard clip.timelineStartFrame == cursorTimeline,
                  clip.sourceStartFrame == cursorSource else {
                return false
            }
            cursorTimeline = clip.timelineEndFrame
            cursorSource = clip.sourceEndFrame
        }
        // Untrimmed tail: the covered source must equal the full media length.
        guard let mediaFrameCount = videoClips.last?.sourceMediaFrameCount,
              cursorSource == mediaFrameCount else {
            return false
        }
        return true
    }

    /// rev430 atomic B — existing pure-split project-open direct-source fast path.
    ///
    /// A saved same-source clip-split project (e.g. one video cut into hundreds of
    /// pieces) restores N clips that form a strict pure single-loaded-source full-length
    /// identity: atomic A's `nleTimelineOutputMatchesSingleLoadedSource` (one video
    /// track, one canonical file source, one shared non-empty `sourceInstanceID`,
    /// uniform fps, gapless in-order cover of the whole source). When the actually
    /// loaded playback selection (`selectedVideoURL`) is that same on-disk file, the
    /// direct file player already emits byte-for-byte the timeline output, so the open
    /// prepares that ORIGINAL file player once instead of building the N-segment
    /// AVComposition — no `scheduleNLEMultisourcePlayerRebuild`, no
    /// `nle_multisource_composition_rebuild_*`. The per-clip model/indexes are restored
    /// unchanged by the caller; only the media route changes.
    ///
    /// Fail closed: returns `false` (caller keeps the composition rebuild) for any
    /// trim/reorder/gap/overlap/multi-source/different-`sourceInstanceID` timeline, or a
    /// loaded-source mismatch — a missing/moved file (`selectedVideoURL` nil, different,
    /// or not on disk) or a Photos-library project (no synchronous file player). The
    /// loaded-source match is an EXTRA guard beyond the clip-only classifier so a project
    /// whose clips describe source X but whose loaded player is source Y (or no file)
    /// never plays or exports the wrong media through the direct route.
    @discardableResult
    func prepareDirectSingleLoadedSourcePlayerForProjectOpen(
        clips: [AISSProjectMappedClip]
    ) -> Bool {
        guard Self.nleTimelineOutputMatchesSingleLoadedSource(clips: clips) else {
            return false
        }
        guard let loadedURL = selectedVideoURL,
              loadedURL.isFileURL,
              let firstVideoClip = clips.first(where: {
                  Self.isNLEVideoRuntimeClip($0) && $0.timelineEndFrame > $0.timelineStartFrame
              }),
              let clipSourceURL = firstVideoClip.sourceURL,
              Self.nleRuntimeSourceKey(for: loadedURL) == Self.nleRuntimeSourceKey(for: clipSourceURL),
              let resolvedURL = resolvedFileBackedRuntimeURL(for: firstVideoClip) else {
            return false
        }

        // Invalidate any prior / in-flight composition so a late completion can never
        // overwrite the direct player, and drop any composition export/waveform override
        // so burned export uses the ORIGINAL source (no stale override on repeated
        // reopen). `reconcileNLERuntimeAssets` already recorded this source's runtime
        // lease + security scope before this call, so the retained lease stays valid.
        nleMultisourceCompositionGeneration += 1
        nleMultisourceCompositionTask?.cancel()
        nleMultisourceCompositionTask = nil
        nleMultisourceCompositionInFlightRequest = nil
        pendingNLEMultisourcePlaybackGeneration = nil
        pendingNLEMultisourcePlaybackPreservesSelection = false
        pendingNLEMultisourcePlaybackAfterRuntimeReattach = false
        pendingNLEMultisourcePlaybackAfterRuntimeReattachPreservesSelection = false
        loadedMediaRuntimeOverrides = nil

        // Ask AVFoundation to load the long-file properties asynchronously before
        // creating AVPlayerItem on the main actor. This preserves actor safety and
        // prevents project restore from synchronously probing the source file.
        let sourceAsset = nleRuntimeAssetByClipID[firstVideoClip.id]
            ?? Self.previewAsset(for: resolvedURL)
        let generation = nleMultisourceCompositionGeneration
        let targetFrame = FrameClockSync.clampedFrame(
            videoState.currentFrame,
            totalFrames: max(videoState.totalFrames, nleTimelineTotalFrames)
        )
        let startedAt = ProcessInfo.processInfo.systemUptime
        directProjectOpenPlayerPreparationTask?.cancel()
        directProjectOpenPlayerPreparationTask = Task { [weak self] in
            var preloadStatus = "ready"
            do {
                _ = try await sourceAsset.load(.isPlayable)
                _ = try await sourceAsset.load(.duration)
            } catch is CancellationError {
                return
            } catch {
                // Keep playback available if metadata preloading fails; the normal
                // AVPlayerItem path can still recover and report its own diagnostics.
                preloadStatus = "fallback_after_preload_error"
            }
            guard !Task.isCancelled, let self,
                  self.nleMultisourceCompositionGeneration == generation else { return }
            self.prepareLoadedMediaPlayer(for: sourceAsset)
            self.seek(toFrame: targetFrame, exact: true, clearsSelection: false)
            self.logAutomation(
                "nle_project_open_media_route",
                fields: self.fieldsWithProjectOpenTrace([
                    "route": .string("direct_source_identity"),
                    "clip_count": .int(clips.count),
                    "composition_generation": .int(generation),
                    "player_present": .bool(self.player != nil),
                    "preload_status": .string(preloadStatus),
                    "player_prepare_elapsed_ms": .double(
                        Double(nleMulticlipOperationElapsedMilliseconds(since: startedAt))
                    ),
                    "status": .string("direct_source_ready")
                ], context: self.currentProjectOpenTraceContext())
            )
        }

        // Load the waveform peaks from the direct source (identical samples to the
        // composition, same decode cost, but no composition build). Restored speech
        // ranges (VAD) are left untouched — only the peaks surface is reset.
        reloadDirectSingleLoadedSourceWaveformPeaks(from: resolvedURL)

        logAutomation(
            "nle_project_open_media_route",
            fields: fieldsWithProjectOpenTrace([
                "route": .string("direct_source_identity"),
                "clip_count": .int(clips.count),
                "composition_rebuild_requested": .bool(false),
                "nle_multisource_composition_rebuild_requested": .int(0),
                "nle_multisource_composition_rebuild_completed": .int(0),
                "composition_generation": .int(nleMultisourceCompositionGeneration),
                "single_loaded_source_identity": .bool(true),
                "player_present": .bool(player != nil),
                "player_asset_identity_digest": .string(
                    Self.nleWaveformCacheKeyDigest(Self.nleRuntimeSourceKey(for: resolvedURL))
                ),
                "status": .string("player_preparation_scheduled")
            ], context: currentProjectOpenTraceContext())
        )
        return true
    }

    /// Peaks-only waveform (re)load for the pure single-source direct-open route.
    /// Mirrors the composition reload's peaks reset but keeps the restored
    /// `waveformSpeechRanges` (VAD) untouched — only the peaks surface is reset — and
    /// decodes from the direct file, never a composition.
    private func reloadDirectSingleLoadedSourceWaveformPeaks(from url: URL) {
        cancelWaveformLoad(resetState: false)
        let waveformRequestID = UUID()
        self.waveformRequestID = waveformRequestID
        waveformProgressApplicationState.reset(for: waveformRequestID)
        waveformPartialReadyUptime = nil
        waveformPresentationStore.replace(
            peaks: [],
            cache: .empty,
            loadState: .loading(requestID: waveformRequestID)
        )
        scheduleWaveformLoad(from: url, requestID: waveformRequestID)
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

    /// A signature of the samples the timeline actually emits — its playback and
    /// waveform output — that is invariant to a *pure same-source split* (inserting
    /// a cut boundary only) but changes for any edit that alters the emitted samples
    /// (trim, delete, ripple, reorder, append, different-source change, speed).
    ///
    /// A split replaces one clip with two contiguous same-source halves whose union
    /// is the original clip. Because this function coalesces consecutive same-source,
    /// timeline- and source-contiguous clips on the same track into one run, the
    /// internal cut position — the only thing a split changes — does not appear in
    /// the signature. `nleMediaOutputUnchanged` therefore returns `true` only when the
    /// two clip sets emit byte-identical media, which is the proof-of-purity gate for
    /// the zero-rebuild / zero-waveform-recompute split route.
    nonisolated static func nleMediaOutputSignature(
        clips: [AISSProjectMappedClip],
        timelineFPS: Double
    ) -> String {
        let normalizedTimelineFPS = FrameClockSync.normalizeFPS(timelineFPS)
        let ordered = clips
            .filter { $0.kind == .video && $0.timelineEndFrame > $0.timelineStartFrame }
            .sorted { lhs, rhs in
                if lhs.timelineTrackOrder != rhs.timelineTrackOrder {
                    return lhs.timelineTrackOrder < rhs.timelineTrackOrder
                }
                if lhs.timelineStartFrame != rhs.timelineStartFrame {
                    return lhs.timelineStartFrame < rhs.timelineStartFrame
                }
                return lhs.order < rhs.order
            }
        struct MediaOutputRun {
            let trackKey: String
            let media: String
            let sourceFPS: Int
            var timelineStartFrame: Int
            var timelineEndFrame: Int
            var sourceStartFrame: Int
            var sourceEndFrame: Int
        }
        var runs: [MediaOutputRun] = []
        for clip in ordered {
            let trackKey = [
                Self.cacheEscaped(clip.timelineTrackID),
                Self.cacheEscaped(clip.timelineTrackType),
                "\(clip.timelineTrackOrder)"
            ].joined(separator: ":")
            // I/O-free source identity: two halves of a split share the same
            // `sourceURL`, so the split coalesces; a different source appends a new
            // run. (File size/mod-date are not needed here — the same underlying
            // file cannot change between the before/after of one split operation.)
            let media: String
            if let sourceURL = clip.sourceURL {
                media = "url:\(Self.cacheEscaped(Self.nleRuntimeSourceKey(for: sourceURL)))"
            } else {
                media = "gen:\(Self.cacheEscaped(clip.displayName)):\(clip.sourceMediaFrameCount)"
            }
            let sourceFPS = Self.cacheInteger(FrameClockSync.normalizeFPS(clip.fps), scale: 1_000)
            if var last = runs.last,
               last.trackKey == trackKey,
               last.media == media,
               last.sourceFPS == sourceFPS,
               last.timelineEndFrame == clip.timelineStartFrame,
               last.sourceEndFrame == clip.sourceStartFrame {
                last.timelineEndFrame = clip.timelineEndFrame
                last.sourceEndFrame = clip.sourceEndFrame
                runs[runs.count - 1] = last
            } else {
                runs.append(
                    MediaOutputRun(
                        trackKey: trackKey,
                        media: media,
                        sourceFPS: sourceFPS,
                        timelineStartFrame: clip.timelineStartFrame,
                        timelineEndFrame: clip.timelineEndFrame,
                        sourceStartFrame: clip.sourceStartFrame,
                        sourceEndFrame: clip.sourceEndFrame
                    )
                )
            }
        }
        let body = runs.map { run in
            [
                "track=\(run.trackKey)",
                "tl=\(run.timelineStartFrame)-\(run.timelineEndFrame)",
                "src=\(run.sourceStartFrame)-\(run.sourceEndFrame)",
                "src_fps=\(run.sourceFPS)",
                "media=\(run.media)"
            ].joined(separator: ";")
        }.joined(separator: "|")
        return [
            "nle_media_out",
            "v1",
            "timeline_fps=\(Self.cacheInteger(normalizedTimelineFPS, scale: 1_000))",
            body.isEmpty ? "empty" : body
        ].joined(separator: "|")
    }

    /// Fail-closed proof that two clip sets emit byte-identical media (see
    /// `nleMediaOutputSignature`). Only a proven-pure split earns the zero-rebuild
    /// route; anything else keeps the full composition/waveform rebuild.
    nonisolated static func nleMediaOutputUnchanged(
        previousClips: [AISSProjectMappedClip],
        updatedClips: [AISSProjectMappedClip],
        timelineFPS: Double
    ) -> Bool {
        nleMediaOutputSignature(clips: previousClips, timelineFPS: timelineFPS)
            == nleMediaOutputSignature(clips: updatedClips, timelineFPS: timelineFPS)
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
