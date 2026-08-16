import AVFoundation
import Foundation

extension ContentViewModel {
    func makeNLEClipReorderDocumentSnapshot() -> ClipReorderDocumentSnapshot {
        ClipReorderDocumentSnapshot(
            documentIdentity: nleClipReorderDocumentIdentity(),
            timeline: currentNLETimelineEditSnapshot(),
            subtitles: subtitles,
            subtitleSourceRevision: subtitleSourceRevision,
            subtitleAuthority: nleClipReorderSubtitleAuthority(
                for: nleTimelineClips
            ),
            selectedSubtitleID: selectedSubtitleID,
            playheadFrame: videoState.currentFrame
        )
    }

    func nleClipReorderResolvedSourceURLByClipID() -> [String: URL] {
        var result: [String: URL] = [:]
        for clip in nleTimelineClips where clip.isVideoTimelineClip {
            if let fileURL = resolvedFileBackedRuntimeURL(for: clip) {
                result[clip.id] = fileURL
            } else if let runtimeURL = (nleRuntimeAssetByClipID[clip.id] as? AVURLAsset)?.url {
                result[clip.id] = runtimeURL
            } else if let sourceURL = clip.sourceURL {
                result[clip.id] = sourceURL
            }
        }
        return result
    }

    func nleClipReorderDocumentIdentity() -> ClipReorderDocumentIdentity {
        ClipReorderDocumentIdentity(
            loadedProjectURL: loadedAISSProjectURL?.standardizedFileURL,
            editableFinalTrackURL: projectEditableFinalTrackURL?.standardizedFileURL,
            selectedVideoURL: selectedVideoURL?.standardizedFileURL,
            photoLibraryIdentifier: selectedPhotoLibraryVideoIdentifier
        )
    }

    func beginNLEClipReorderPreviewSession() {
        isNLEClipReorderPreviewSessionActive = true
        nleClipReorderPreviewPlayerRebuildTask?.cancel()
        nleClipReorderPreviewPlayerRebuildTask = nil
        nleClipReorderPreviewPendingFocusFrame = nil
        nleClipReorderPreviewLastPlayerRebuildUptime = 0
        subtitleAutosaveTask?.cancel()
        subtitleAutosaveTask = nil
    }

    func endNLEClipReorderPreviewSession() {
        guard isNLEClipReorderPreviewSessionActive else { return }
        isNLEClipReorderPreviewSessionActive = false
        nleClipReorderPreviewPlayerRebuildTask?.cancel()
        nleClipReorderPreviewPlayerRebuildTask = nil
        nleClipReorderPreviewPendingFocusFrame = nil
        nleClipReorderPreviewLastPlayerRebuildUptime = 0
        scheduleAutosaveBackupIfNeeded()
    }

    /// Returns `true` when a durable write must be rejected because the visible
    /// clip/subtitle order is still a cancelable preview.
    func blocksPersistenceForNLEClipReorder(silent: Bool) -> Bool {
        guard isNLEClipReorderPreviewSessionActive else { return false }
        if !silent {
            statusMessage = AppUIStrings.clipReorderModeFinishBeforeSaveMessage
        }
        return true
    }

    @discardableResult
    func previewNLEClipReorder(
        from snapshot: ClipReorderDocumentSnapshot,
        orderedClipIDs: [String],
        activeClipID: String?
    ) -> Bool {
        guard let reordered = nleClipsMovedForPreview(
            nleTimelineClips,
            orderedClipIDs: orderedClipIDs,
            activeClipID: activeClipID,
            timelineFPS: snapshot.timeline.nleTimelinePrimaryFPS
        ) else {
            return false
        }
        let reorderedSubtitles: [SubtitleSegment]
        switch snapshot.subtitleAuthority {
        case .sourceStructure:
            guard let projectedSubtitles = sourceStructuredSubtitlesForNLEClipReorder(
                clips: reordered,
                timelineFPS: snapshot.timeline.nleTimelinePrimaryFPS,
                fallbackSubtitles: snapshot.subtitles
            ) else {
                return false
            }
            reorderedSubtitles = projectedSubtitles
        case .visibleTimeline:
            // A newly saved project can carry the source-structure marker but
            // no source domain assets. That document's frame sidecar remains
            // the only caption truth, exactly like a legacy project. Snapshot
            // this authority at mode entry so a partially hydrating source
            // project never falls through to the visible-array path.
            guard nleClipReorderVisibleTimelineAuthorityIsStillValid(
                for: snapshot.timeline.nleTimelineClips
            ) else {
                return false
            }
            reorderedSubtitles = NLESubtitleTrimSync.recomputedSubtitles(
                previousClips: snapshot.timeline.nleTimelineClips,
                updatedClips: reordered,
                subtitles: snapshot.subtitles,
                fps: snapshot.timeline.nleTimelinePrimaryFPS
            )
        }
        let currentClips = nleTimelineClips
        reconcileNLERuntimeAssets(previousClips: currentClips, updatedClips: reordered)
        nleTimelineClips = reordered
        let speechRemap = remappedSpeechRangesAfterNLETimelineClipMapping(
            previousClips: snapshot.timeline.nleTimelineClips,
            updatedClips: reordered,
            from: snapshot.timeline.waveformSpeechRanges
        )
        waveformSpeechRanges = speechRemap.ranges
        resetWaveformSpeechRegionDisplayProgress()
        waveformSpeechRegionLoadState = waveformSpeechRanges.isEmpty
            ? .idle
            : .loaded(
                requestID: UUID(),
                rangeCount: waveformSpeechRanges.count,
                detectorLabel: "Reused VAD"
            )
        subtitles = reorderedSubtitles
        if let activeClipID, reordered.contains(where: { $0.id == activeClipID }) {
            selectedNLEClipID = activeClipID
        }
        scheduleNLEClipReorderLivePlayerPreview(focusFrame: snapshot.playheadFrame)
        return true
    }

    /// Each drag sample moves exactly one active clip from the currently
    /// visible order. Subtitle and speech remapping still use the immutable
    /// entry snapshot below, avoiding cumulative frame rounding while keeping
    /// the hot path to one package edit instead of rebuilding every prefix.
    private func nleClipsMovedForPreview(
        _ sourceClips: [AISSProjectMappedClip],
        orderedClipIDs: [String],
        activeClipID: String?,
        timelineFPS: Double
    ) -> [AISSProjectMappedClip]? {
        let currentVideoIDs = sourceClips
            .filter(\.isVideoTimelineClip)
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
            .map(\.id)
        guard currentVideoIDs.count == orderedClipIDs.count,
              Set(currentVideoIDs) == Set(orderedClipIDs),
              Set(orderedClipIDs).count == orderedClipIDs.count else {
            return nil
        }
        guard currentVideoIDs != orderedClipIDs else { return sourceClips }
        guard let activeClipID,
              let targetIndex = orderedClipIDs.firstIndex(of: activeClipID),
              currentVideoIDs.contains(activeClipID),
              case let .success(.moved(result)) = NLESingleVideoTrackEditor.apply(
                  .moveToIndex(clipID: activeClipID, sameTrackIndex: targetIndex),
                  to: sourceClips,
                  timelineFPS: timelineFPS
              ) else {
            return nil
        }
        let resultVideoIDs = result.clips
            .filter(\.isVideoTimelineClip)
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
            .map(\.id)
        guard resultVideoIDs == orderedClipIDs else { return nil }
        return result.clips
    }

    func settleNLEClipReorderPreview(from snapshot: ClipReorderDocumentSnapshot) {
        nleClipReorderPreviewPlayerRebuildTask?.cancel()
        nleClipReorderPreviewPlayerRebuildTask = nil
        nleClipReorderPreviewPendingFocusFrame = nil
        guard nleTimelineClips != snapshot.timeline.nleTimelineClips else { return }
        publishNLEClipReorderPresentation(
            focusFrame: snapshot.playheadFrame,
            reason: "clip_reorder_preview_settled"
        )
    }

    func cancelNLEClipReorder(from snapshot: ClipReorderDocumentSnapshot) {
        nleClipReorderPreviewPlayerRebuildTask?.cancel()
        nleClipReorderPreviewPlayerRebuildTask = nil
        nleClipReorderPreviewPendingFocusFrame = nil
        let previousClips = nleTimelineClips
        nleTimelinePrimaryFPS = snapshot.timeline.nleTimelinePrimaryFPS
        reconcileNLERuntimeAssets(
            previousClips: previousClips,
            updatedClips: snapshot.timeline.nleTimelineClips
        )
        nleTimelineClips = snapshot.timeline.nleTimelineClips
        selectedNLEClipID = snapshot.timeline.selectedNLEClipID
        waveformSpeechRanges = snapshot.timeline.waveformSpeechRanges
        resetWaveformSpeechRegionDisplayProgress()
        waveformSpeechRegionLoadState = waveformSpeechRanges.isEmpty
            ? .idle
            : .loaded(
                requestID: UUID(),
                rangeCount: waveformSpeechRanges.count,
                detectorLabel: "Reused VAD"
            )
        subtitles = snapshot.subtitles
        selectedSubtitleID = snapshot.selectedSubtitleID
        reconcileNLEClipReorderSourceProjectionAfterCancel(
            fallbackSubtitles: snapshot.subtitles,
            reason: "clip_reorder_cancel"
        )
        publishNLEClipReorderPresentation(
            focusFrame: snapshot.playheadFrame,
            reason: "clip_reorder_cancel"
        )
    }

    /// Removes only the reorder permutation after a newer clip/subtitle mutation
    /// arrives. The newer document is projected back through the original clip
    /// order instead of being overwritten by the stale entry snapshot.
    @discardableResult
    func cancelNLEClipReorderPreservingConcurrentChanges(
        from snapshot: ClipReorderDocumentSnapshot
    ) -> Bool {
        nleClipReorderPreviewPlayerRebuildTask?.cancel()
        nleClipReorderPreviewPlayerRebuildTask = nil
        nleClipReorderPreviewPendingFocusFrame = nil

        if snapshot.subtitleAuthority == .visibleTimeline,
           !nleClipReorderVisibleTimelineAuthorityIsStillValid(
               for: snapshot.timeline.nleTimelineClips
           ) {
            // Source truth appearing during a frame-sidecar session is an
            // infrastructure transition, not a concurrent user edit. Restore
            // the complete entry document, then reconcile projection against
            // that canonical clip order instead of inverse-mapping a partial
            // hydration result that may already have omitted visible rows.
            cancelNLEClipReorder(from: snapshot)
            return true
        }

        let currentClips = nleTimelineClips
        let currentSubtitles = subtitles
        let currentVideoClipCount = currentClips.lazy.filter(\.isVideoTimelineClip).count
        guard currentVideoClipCount > 1 else {
            // A concurrent delete/project mutation has removed any meaningful
            // permutation. Preserve that newer state and let the caller close
            // the preview gate instead of trapping the editor in reorder mode.
            return true
        }
        guard let restoredOrder = nleClipReorderCancellationOrder(
            currentClips: currentClips,
            originalClips: snapshot.timeline.nleTimelineClips
        ), let restoredClips = nleClipsReordered(
            currentClips,
            orderedClipIDs: restoredOrder,
            timelineFPS: nleTimelinePrimaryFPS
        ) else {
            // Invalid concurrent topology cannot be inverse-projected safely.
            // The entry snapshot is the last known-valid cancel target and,
            // unlike leaving the gate active, guarantees an immediate exit.
            cancelNLEClipReorder(from: snapshot)
            return true
        }

        let restoredSubtitles: [SubtitleSegment]
        if usesSourceSubtitleStructure {
            if let projectedSubtitles = sourceStructuredSubtitlesForNLEClipReorder(
                clips: restoredClips,
                timelineFPS: nleTimelinePrimaryFPS,
                fallbackSubtitles: currentSubtitles
            ) {
                restoredSubtitles = projectedSubtitles
            } else {
                // Source domains can be evicted or rehydrated asynchronously.
                // Frame-remap the newer visible captions so cancel still
                // removes the preview permutation without dropping edits.
                restoredSubtitles = NLESubtitleTrimSync.recomputedSubtitles(
                    previousClips: currentClips,
                    updatedClips: restoredClips,
                    subtitles: currentSubtitles,
                    fps: nleTimelinePrimaryFPS
                )
            }
        } else {
            restoredSubtitles = NLESubtitleTrimSync.recomputedSubtitles(
                previousClips: currentClips,
                updatedClips: restoredClips,
                subtitles: currentSubtitles,
                fps: nleTimelinePrimaryFPS
            )
        }

        let speechRemap = remappedSpeechRangesAfterNLETimelineClipMapping(
            previousClips: currentClips,
            updatedClips: restoredClips,
            from: waveformSpeechRanges
        )
        reconcileNLERuntimeAssets(previousClips: currentClips, updatedClips: restoredClips)
        nleTimelineClips = restoredClips
        waveformSpeechRanges = speechRemap.ranges
        resetWaveformSpeechRegionDisplayProgress()
        waveformSpeechRegionLoadState = waveformSpeechRanges.isEmpty
            ? .idle
            : .loaded(
                requestID: UUID(),
                rangeCount: waveformSpeechRanges.count,
                detectorLabel: "Reused VAD"
            )
        subtitles = restoredSubtitles
        reconcileNLEClipReorderSourceProjectionAfterCancel(
            fallbackSubtitles: restoredSubtitles,
            reason: "clip_reorder_conflict_cancel"
        )
        if let selectedNLEClipID,
           !restoredClips.contains(where: { $0.id == selectedNLEClipID }) {
            self.selectedNLEClipID = restoredClips
                .filter(\.isVideoTimelineClip)
                .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
                .first?.id
        }
        if let selectedSubtitleID,
           !subtitles.contains(where: { $0.id == selectedSubtitleID }) {
            self.selectedSubtitleID = nil
        }
        publishNLEClipReorderPresentation(
            focusFrame: videoState.currentFrame,
            reason: "clip_reorder_conflict_cancel"
        )
        return true
    }

    @discardableResult
    func confirmNLEClipReorder(from snapshot: ClipReorderDocumentSnapshot) -> Bool {
        nleClipReorderPreviewPlayerRebuildTask?.cancel()
        nleClipReorderPreviewPlayerRebuildTask = nil
        nleClipReorderPreviewPendingFocusFrame = nil
        guard nleTimelineClips != snapshot.timeline.nleTimelineClips else {
            return true
        }
        switch snapshot.subtitleAuthority {
        case .sourceStructure:
            guard sourceStructuredSubtitlesForNLEClipReorder(
                clips: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS,
                fallbackSubtitles: subtitles
            ) != nil else {
                cancelNLEClipReorder(from: snapshot)
                return true
            }
        case .visibleTimeline:
            guard nleClipReorderVisibleTimelineAuthorityIsStillValid(
                for: snapshot.timeline.nleTimelineClips
            ) else {
                cancelNLEClipReorder(from: snapshot)
                return true
            }
        }
        registerNLETimelineEdit(
            before: snapshot.timeline,
            beforeSubtitles: snapshot.subtitles
        )
        refreshNLETimelineUnsavedChanges()
        publishNLEClipReorderPresentation(
            focusFrame: snapshot.playheadFrame,
            reason: "clip_reorder_confirm"
        )
        logAutomation(
            "nle_clip_reorder_confirmed",
            fields: [
                "clip_count": .int(nleTimelineClips.filter(\.isVideoTimelineClip).count),
                "status": .string("ok")
            ]
        )
        return true
    }

    private func nleClipsReordered(
        _ sourceClips: [AISSProjectMappedClip],
        orderedClipIDs: [String],
        timelineFPS: Double
    ) -> [AISSProjectMappedClip]? {
        let sourceVideoIDs = sourceClips
            .filter(\.isVideoTimelineClip)
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
            .map(\.id)
        guard sourceVideoIDs.count == orderedClipIDs.count,
              Set(sourceVideoIDs) == Set(orderedClipIDs) else {
            return nil
        }

        var working = sourceClips
        for (targetIndex, clipID) in orderedClipIDs.enumerated() {
            let currentVideoIDs = working
                .filter(\.isVideoTimelineClip)
                .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
                .map(\.id)
            guard let currentIndex = currentVideoIDs.firstIndex(of: clipID) else { return nil }
            guard currentIndex != targetIndex else { continue }
            guard case let .success(.moved(result)) = NLESingleVideoTrackEditor.apply(
                .moveToIndex(clipID: clipID, sameTrackIndex: targetIndex),
                to: working,
                timelineFPS: timelineFPS
            ) else {
                return nil
            }
            working = result.clips
        }
        return working
    }

    private func nleClipReorderCancellationOrder(
        currentClips: [AISSProjectMappedClip],
        originalClips: [AISSProjectMappedClip]
    ) -> [String]? {
        let currentVideoClips = currentClips
            .filter(\.isVideoTimelineClip)
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
        let originalVideoClips = originalClips
            .filter(\.isVideoTimelineClip)
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
        guard !currentVideoClips.isEmpty, !originalVideoClips.isEmpty else { return nil }

        let originalRankByID = Dictionary(
            uniqueKeysWithValues: originalVideoClips.enumerated().map { ($0.element.id, $0.offset) }
        )
        func inferredOriginalRank(for clip: AISSProjectMappedClip) -> Int? {
            if let exact = originalRankByID[clip.id] { return exact }
            let candidates = originalVideoClips.enumerated().filter { _, original in
                if !clip.sourceInstanceID.isEmpty,
                   clip.sourceInstanceID == original.sourceInstanceID {
                    return true
                }
                return clip.sourceURL != nil && clip.sourceURL == original.sourceURL
            }
            return candidates.max { lhs, rhs in
                let lhsOverlap = max(
                    0,
                    min(clip.sourceEndFrame, lhs.element.sourceEndFrame)
                        - max(clip.sourceStartFrame, lhs.element.sourceStartFrame)
                )
                let rhsOverlap = max(
                    0,
                    min(clip.sourceEndFrame, rhs.element.sourceEndFrame)
                        - max(clip.sourceStartFrame, rhs.element.sourceStartFrame)
                )
                if lhsOverlap != rhsOverlap { return lhsOverlap < rhsOverlap }
                let lhsDistance = abs(
                    Int64(clip.sourceStartFrame) - Int64(lhs.element.sourceStartFrame)
                )
                let rhsDistance = abs(
                    Int64(clip.sourceStartFrame) - Int64(rhs.element.sourceStartFrame)
                )
                if lhsDistance != rhsDistance { return lhsDistance > rhsDistance }
                return lhs.offset > rhs.offset
            }?.offset
        }

        return currentVideoClips.enumerated().map { currentIndex, clip in
            (
                clip: clip,
                rank: inferredOriginalRank(for: clip) ?? (originalVideoClips.count + currentIndex),
                currentIndex: currentIndex
            )
        }.sorted { lhs, rhs in
            if lhs.rank != rhs.rank { return lhs.rank < rhs.rank }
            if lhs.clip.sourceStartFrame != rhs.clip.sourceStartFrame {
                return lhs.clip.sourceStartFrame < rhs.clip.sourceStartFrame
            }
            return lhs.currentIndex < rhs.currentIndex
        }.map(\.clip.id)
    }

    private func sourceStructuredSubtitlesForNLEClipReorder(
        clips: [AISSProjectMappedClip],
        timelineFPS: Double,
        fallbackSubtitles: [SubtitleSegment]
    ) -> [SubtitleSegment]? {
        guard usesSourceSubtitleStructure else { return nil }
        let keyByClipID = sourceSubtitleKeyByClipID(for: clips)
        let videoClips = clips.filter(\.isVideoTimelineClip)
        guard videoClips.allSatisfy({ clip in
            keyByClipID[clip.id]?.isEmpty == false
        }) else {
            return nil
        }
        guard case let .projected(projection) = NLESourceSubtitleProjection.project(
            clips: clips,
            timelineFPS: timelineFPS,
            sourceKeyByClipID: keyByClipID,
            domains: nleSourceSubtitleStore.domains,
            overlays: nleSourceSubtitleStore.overlays
        ) else {
            return nil
        }
        let expectedSourceKeys = Set(
            videoClips.compactMap { keyByClipID[$0.id] }
        )
        guard expectedSourceKeys == Set(projection.sourceKeys) else {
            return nil
        }
        let hasCompleteSourceContent = expectedSourceKeys.allSatisfy { key in
            nleSourceSubtitleStore.domains[key] != nil
                || !(nleSourceSubtitleStore.overlays[key]?.isEmpty ?? true)
        }
        guard hasCompleteSourceContent || fallbackSubtitles.allSatisfy(\.isGap) else {
            return nil
        }
        return preservingSubtitlePersistentIndices(
            NLESourceSubtitleProjection.subtitleSegments(for: projection)
                + fallbackSubtitles.filter(\.isGap),
            basedOn: fallbackSubtitles
        )
    }

    private func nleClipReorderSubtitleAuthority(
        for clips: [AISSProjectMappedClip]
    ) -> ClipReorderSubtitleAuthority {
        guard usesSourceSubtitleStructure else { return .visibleTimeline }
        guard let sourceKeys = nleClipReorderSourceKeys(for: clips) else {
            // A marker project whose media identity has not resolved yet can
            // still hydrate source truth later. Keep it on the fail-closed
            // path instead of treating the missing key as missing content.
            return .sourceStructure
        }
        let hasResidentSourceTruth = latestSourceSubtitleProjection != nil
            || sourceKeys.contains { key in
                nleSourceSubtitleStore.domains[key] != nil
                    || !(nleSourceSubtitleStore.overlays[key]?.isEmpty ?? true)
            }
        let hasPendingRecognition = sourceSubtitleRecognitionTask != nil
        let hasPersistedSourceTruth = nleClipReorderHasPersistedSourceTruth(
            for: sourceKeys
        )
        return hasResidentSourceTruth || hasPendingRecognition || hasPersistedSourceTruth
            ? .sourceStructure
            : .visibleTimeline
    }

    /// The visible-timeline fallback is valid only while no source truth has
    /// appeared since the entry snapshot. Source hydration and recognition
    /// install on the main actor, so this synchronous check prevents a partial
    /// source domain from being mixed with a frame-sidecar reorder.
    private func nleClipReorderVisibleTimelineAuthorityIsStillValid(
        for clips: [AISSProjectMappedClip]
    ) -> Bool {
        guard usesSourceSubtitleStructure else {
            // The runtime gate outranks a stale projection left by an earlier
            // source-backed session.
            return sourceSubtitleRecognitionTask == nil
        }
        guard let sourceKeys = nleClipReorderSourceKeys(for: clips) else {
            return false
        }
        return latestSourceSubtitleProjection == nil
            && sourceKeys.allSatisfy { key in
                nleSourceSubtitleStore.domains[key] == nil
                    && (nleSourceSubtitleStore.overlays[key]?.isEmpty ?? true)
            }
            && sourceSubtitleRecognitionTask == nil
            && !nleClipReorderHasPersistedSourceTruth(for: sourceKeys)
    }

    private func nleClipReorderSourceKeys(
        for clips: [AISSProjectMappedClip]
    ) -> Set<String>? {
        let keyByClipID = sourceSubtitleKeyByClipID(for: clips)
        var keys: Set<String> = []
        for clip in clips where clip.isVideoTimelineClip {
            guard let key = keyByClipID[clip.id], !key.isEmpty else {
                return nil
            }
            keys.insert(key)
        }
        return keys
    }

    private func nleClipReorderHasPersistedSourceTruth(
        for sourceKeys: Set<String>
    ) -> Bool {
        guard let projectURL = loadedAISSProjectURL else { return false }
        return sourceKeys.contains { key in
            let urls = [
                AISSProjectSourceSubtitleAssetStore.domainURL(
                    projectURL: projectURL,
                    sourceKey: key
                ),
                AISSProjectSourceSubtitleAssetStore.domainManifestURL(
                    projectURL: projectURL,
                    sourceKey: key
                ),
                AISSProjectSourceSubtitleAssetStore.overlayURL(
                    projectURL: projectURL,
                    sourceKey: key
                ),
                AISSProjectSourceSubtitleAssetStore.overlayManifestURL(
                    projectURL: projectURL,
                    sourceKey: key
                )
            ]
            return urls.contains { FileManager.default.fileExists(atPath: $0.path) }
        }
    }

    private func reconcileNLEClipReorderSourceProjectionAfterCancel(
        fallbackSubtitles: [SubtitleSegment],
        reason: String
    ) {
        guard usesSourceSubtitleStructure else {
            latestSourceSubtitleProjection = nil
            return
        }
        guard sourceStructuredSubtitlesForNLEClipReorder(
            clips: nleTimelineClips,
            timelineFPS: nleTimelinePrimaryFPS,
            fallbackSubtitles: fallbackSubtitles
        ) != nil else {
            // Never leave a projection describing the preview clip topology
            // attached to the restored document. The next complete hydration
            // pass will install fresh source truth on the canonical order.
            latestSourceSubtitleProjection = nil
            return
        }
        _ = reprojectSourceSubtitles(reason: reason)
    }

    private func scheduleNLEClipReorderLivePlayerPreview(focusFrame: Int) {
        nleClipReorderPreviewPendingFocusFrame = focusFrame
        guard nleClipReorderPreviewPlayerRebuildTask == nil else { return }
        nleClipReorderPreviewPlayerRebuildTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.nleClipReorderPreviewPlayerRebuildTask = nil }
            while self.isNLEClipReorderPreviewSessionActive, !Task.isCancelled {
                let elapsed = ProcessInfo.processInfo.systemUptime
                    - self.nleClipReorderPreviewLastPlayerRebuildUptime
                if self.nleClipReorderPreviewLastPlayerRebuildUptime > 0,
                   elapsed < 0.05 {
                    do {
                        try await Task.sleep(
                            nanoseconds: UInt64(((0.05 - elapsed) * 1_000_000_000).rounded(.up))
                        )
                    } catch {
                        return
                    }
                }
                guard self.isNLEClipReorderPreviewSessionActive,
                      !Task.isCancelled,
                      let latestFocusFrame = self.nleClipReorderPreviewPendingFocusFrame else {
                    return
                }
                self.nleClipReorderPreviewPendingFocusFrame = nil
                self.nleClipReorderPreviewLastPlayerRebuildUptime =
                    ProcessInfo.processInfo.systemUptime
                self.scheduleNLEMultisourcePlayerRebuild(
                    reason: "clip_reorder_live_preview",
                    focusFrame: latestFocusFrame,
                    preservesExistingSpeechRanges: true,
                    preservesExistingWaveform: true
                )
                guard self.nleClipReorderPreviewPendingFocusFrame != nil else {
                    return
                }
            }
        }
    }

    private func publishNLEClipReorderPresentation(
        focusFrame: Int,
        reason: String
    ) {
        let totalFrames = max(0, nleTimelineClips.map(\.timelineEndFrame).max() ?? 0)
        let clampedFocusFrame = min(max(0, focusFrame), totalFrames)
        refreshNLETimelinePresentation(
            focusFrame: clampedFocusFrame,
            sourceName: selectedNLEClipID.flatMap { selectedID in
                nleTimelineClips.first(where: { $0.id == selectedID })?.displayName
            } ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        seek(toFrame: clampedFocusFrame, exact: true, clearsSelection: false)
        scheduleNLEMultisourcePlayerRebuild(
            reason: reason,
            focusFrame: clampedFocusFrame,
            preservesExistingSpeechRanges: true
        )
    }
}
