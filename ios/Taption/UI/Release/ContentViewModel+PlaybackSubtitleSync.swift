import Foundation
import Combine
import AVFoundation
import Photos
import QuartzCore

nonisolated enum PlaybackActiveSubtitleSyncDiagnosticPolicy {
    static func shouldLog(
        isInteractionActive: Bool,
        isBoundaryTransaction: Bool,
        isPlaying: Bool,
        selectionSyncPolicy: String
    ) -> Bool {
        guard !isInteractionActive else { return false }
        if isBoundaryTransaction { return true }
        if !isPlaying { return true }
        return selectionSyncPolicy != "unchanged"
    }
}

extension ContentViewModel {
    func resetPlaybackVisualActiveSubtitleState() {
        hasPlaybackVisualActiveSubtitleState = false
        if playbackVisualActiveSubtitleID != nil {
            playbackVisualActiveSubtitleID = nil
        }
    }

    @discardableResult
    func publishPlaybackVisualActiveSubtitleIfNeeded(
        _ nextID: UUID?,
        previousID: UUID?,
        projection: FrameClockSegmentProjection?,
        currentFrame: Int,
        localizesBoundaryVisualTransaction: Bool,
        presentationSource: ActiveSubtitleVisualTransactionSource = .playback,
        isFinal: Bool = false,
        carriesEditingFollowSelection: Bool = false,
        editingFollowReleasedSelectionID: UUID? = nil
    ) -> Bool {
        hasPlaybackVisualActiveSubtitleState = true
        if localizesBoundaryVisualTransaction {
            // Localized boundary crossing publishes ONLY through the visual
            // transaction bus. Every playback surface that must repaint at the
            // boundary (video overlay, timeline highlight, viewport canvas,
            // playhead badge, editor panel row highlight/auto-scroll) subscribes
            // to the bus, and playback selection sync is deferred while playing,
            // so no root invalidation is needed. The explicit
            // `objectWillChange.send()` that used to fire here re-evaluated the
            // whole ContentView tree at every subtitle boundary during playback
            // — the boundary hitch — solely to refresh the editor panel, which
            // now rides the bus.
            playbackVisualActiveSubtitleID = nextID
            let activeSegment = playbackLocalizedActiveSubtitleSegment(
                nextID: nextID,
                projection: projection
            )
            PlaybackActiveSubtitleVisualTransactionBus.publish(
                PlaybackActiveSubtitleVisualTransaction(
                    currentFrame: currentFrame,
                    sourceName: silentVideoState.sourceName,
                    presentationSource: presentationSource,
                    isFinal: isFinal,
                    previousSubtitleID: previousID,
                    activeSubtitleID: nextID,
                    activeSubtitleText: playbackLocalizedActiveSubtitleText(activeSegment),
                    activeSubtitleSegment: activeSegment,
                    carriesEditingFollowSelection: carriesEditingFollowSelection,
                    editingFollowSelectionID: carriesEditingFollowSelection
                        ? pendingPlaybackSelectionSyncID
                        : nil,
                    editingFollowReleasedSelectionID: editingFollowReleasedSelectionID
                )
            )
            if presentationSource == .playback {
                playbackSyncDiagnostics.visualActiveSubtitlePublishCount += 1
                playbackSyncDiagnostics.visualActiveSubtitleRootPublishSuppressedCount += 1
                playbackSyncDiagnostics.visualActiveSubtitleBusPublishCount += 1
            }
            return true
        }
        guard playbackVisualActiveSubtitleID != nextID else { return false }
        playbackVisualActiveSubtitleID = nextID
        playbackSyncDiagnostics.visualActiveSubtitlePublishCount += 1
        return true
    }

    func playbackLocalizedActiveSubtitleSegment(
        nextID: UUID?,
        projection: FrameClockSegmentProjection?
    ) -> SubtitleSegment? {
        guard let nextID else { return nil }
        let canonicalSegment: SubtitleSegment?
        if projection?.id == nextID {
            canonicalSegment = projection?.segment
        } else {
            let index = nleTimelineDisplay.isCompressed
                ? timelineSubtitleFrameIndexOnDrawnTimeline
                : timelineSubtitleFrameIndex
            canonicalSegment = index.segment(id: nextID)
        }
        guard let canonicalSegment else { return nil }
        return effectiveSubtitlePresentationSegment(canonicalSegment)
    }

    func playbackLocalizedActiveSubtitleText(_ activeSegment: SubtitleSegment?) -> String {
        guard let activeSegment,
              !activeSegment.isGap else {
            return ""
        }
        return SubtitleLineDisplayPolicy.activeSubtitleText(for: activeSegment)
    }

    func publishTimelineScrubVisualTransactionStarted(
        currentFrame: Int,
        source: ActiveSubtitleVisualTransactionSource
    ) {
        publishTimelineScrubVisualTransaction(
            currentFrame: currentFrame,
            source: source,
            isFinal: false
        )
    }

    func publishTimelineScrubVisualTransactionEnded(
        currentFrame: Int,
        source: ActiveSubtitleVisualTransactionSource
    ) {
        publishTimelineScrubVisualTransaction(
            currentFrame: currentFrame,
            source: source,
            isFinal: true
        )
    }

    private func publishTimelineScrubVisualTransaction(
        currentFrame: Int,
        source: ActiveSubtitleVisualTransactionSource,
        isFinal: Bool
    ) {
        let index = nleTimelineDisplay.isCompressed
            ? timelineSubtitleFrameIndexOnDrawnTimeline
            : timelineSubtitleFrameIndex
        let projection = PlaybackSubtitleSync.activeSubtitleProjection(
            in: index,
            currentFrame: currentFrame
        )
        let activeSegment = projection.map {
            effectiveSubtitlePresentationSegment($0.segment)
        }
        PlaybackActiveSubtitleVisualTransactionBus.publish(
            PlaybackActiveSubtitleVisualTransaction(
                currentFrame: currentFrame,
                sourceName: silentVideoState.sourceName,
                presentationSource: source,
                isFinal: isFinal,
                previousSubtitleID: lastPlaybackActiveSubtitleID,
                activeSubtitleID: projection?.id,
                activeSubtitleText: playbackLocalizedActiveSubtitleText(activeSegment),
                activeSubtitleSegment: activeSegment
            )
        )
    }

    @discardableResult
    func syncPlaybackActiveSubtitleIfNeeded(currentFrame: Int) -> Bool {
        // The per-tick active-subtitle resolution must stay O(log n) through the
        // boundary snapshot. Name it so a device stall can prove whether the
        // tick itself, or something else in the same run-loop pass, held the
        // main actor. Free while the stall probe is disarmed.
        MainActorStallProbe.shared.beginScope("playback_active_subtitle_sync")
        defer { MainActorStallProbe.shared.endScope("playback_active_subtitle_sync") }
        announcePlaybackMarkersIfCrossed(currentFrame: currentFrame)
        let previousProjection = lastPlaybackActiveSubtitleProjection
        if let projection = previousProjection,
           timelineDragSession == nil,
           pendingPlaybackSelectionOverride == nil,
           projection.contains(frame: currentFrame),
           playbackSelectionSyncReferenceID == projection.id,
           lastPlaybackActiveSubtitleID == projection.id {
            playbackSyncDiagnostics.activeSubtitleProjectionReuseCount += 1
            playbackLastSyncWasBoundaryTransaction = false
            return false
        }

        let timelineState = playbackTimelineStateForActiveSubtitleSync()
        let selectionIndex = nleTimelineDisplay.isCompressed
            ? timelineSubtitleFrameIndexOnDrawnTimeline
            : timelineState.timelineSubtitleFrameIndex
        let playbackBoundarySnapshot = nleTimelineDisplay.isCompressed
            ? playbackBoundarySnapshotOnDrawnTimeline
            : timelineState.playbackBoundarySnapshot
        let lookup = playbackActiveSubtitleProjection(
            currentFrame: currentFrame,
            boundarySnapshot: playbackBoundarySnapshot,
            fallbackIndex: selectionIndex
        )
        let projection = lookup.projection
        let projectionLookupElapsedMS = lookup.lookupElapsedMS
        let nextID = projection?.id
        let previousID = lastPlaybackActiveSubtitleID
        guard nextID != lastPlaybackActiveSubtitleID else {
            lastPlaybackActiveSubtitleProjection = projection
            playbackLastSyncWasBoundaryTransaction = false
            let pendingBeforeSync = pendingPlaybackSelectionSyncID
            let unchangedPolicy = syncPlaybackSelectionForActiveSubtitleIfNeeded(
                nextID: nextID,
                projection: projection,
                currentFrame: currentFrame
            )
            // No bus transaction is published on this path, so a deferred
            // edit-follow target that moved here must reach the editor through
            // the ordinary selection publish.
            if unchangedPolicy == "deferred_edit_follow",
               pendingPlaybackSelectionSyncID != pendingBeforeSync {
                commitEditingSessionPlaybackSelectionImmediately()
            }
            return false
        }
        let selectedSubtitleIDBeforeSelectionSync = playbackSelectionSyncReferenceID
        let rawSelectedSubtitleIDBeforeSelectionSync = selectedSubtitleID
        var selectionSyncPolicy = syncPlaybackSelectionForActiveSubtitleIfNeeded(
            nextID: nextID,
            projection: projection,
            currentFrame: currentFrame
        )
        lastPlaybackActiveSubtitleID = nextID
        lastPlaybackActiveSubtitleProjection = projection
        let isBoundaryTransaction = previousID != nil && previousID != nextID
        playbackLastSyncWasBoundaryTransaction = isBoundaryTransaction
        let localizesBoundaryVisualTransaction = shouldLocalizePlaybackBoundaryVisualTransaction(
            activeSubtitleChanged: true
        )
        // The editor mirrors a deferred edit-follow target only from a
        // localized playback bus transaction; any other crossing keeps the
        // previous immediate selection publish.
        if selectionSyncPolicy == "deferred_edit_follow",
           !localizesBoundaryVisualTransaction {
            commitEditingSessionPlaybackSelectionImmediately()
            selectionSyncPolicy = "immediate"
        }
        let localizesTimelineScrubVisualTransaction =
            isTimelineNavigationSubtitleSelectionDeferralActive
        let presentationSource: ActiveSubtitleVisualTransactionSource = {
            if localizesTimelineScrubVisualTransaction {
                return isGlobalCanvasOverviewSelectionDeferralActive
                    ? .globalCanvas
                    : .timelineTrackpad
            }
            return .playback
        }()
        let localizesActiveSubtitleVisualTransaction =
            localizesBoundaryVisualTransaction || localizesTimelineScrubVisualTransaction
        let visualActiveSubtitlePublished = (isPlaying || localizesTimelineScrubVisualTransaction)
            ? publishPlaybackVisualActiveSubtitleIfNeeded(
                nextID,
                previousID: previousID,
                projection: projection,
                currentFrame: currentFrame,
                localizesBoundaryVisualTransaction: localizesActiveSubtitleVisualTransaction,
                presentationSource: presentationSource,
                carriesEditingFollowSelection: selectionSyncPolicy == "deferred_edit_follow",
                editingFollowReleasedSelectionID:
                    selectionSyncPolicy == "deferred_edit_follow" && selectedSubtitleID == nil
                        ? rawSelectedSubtitleIDBeforeSelectionSync
                        : nil
            )
            : false
        let localizedBoundarySegmentCount: Int
        switch (previousID, nextID) {
        case (nil, nil):
            localizedBoundarySegmentCount = 0
        case let (previousID?, nextID?):
            localizedBoundarySegmentCount = previousID == nextID ? 1 : 2
        default:
            localizedBoundarySegmentCount = 1
        }
        if isBoundaryTransaction {
            playbackBoundaryTransactionIndex += 1
            playbackSyncDiagnostics.activeSubtitleBoundaryCrossingCount += 1
            // A-2 contract 3: this is the one playing tick where the boundary
            // transaction publishes selection/highlight/text work into the same
            // run-loop pass the retained lanes tick in. Arm the ±2-tick lane
            // agreement window here; the ledger ignores paused crossings, which
            // already belong to the exact drag/seek arm.
            TimelineRetainedLaneFrameSyncLedger.shared
                .notePlaybackSubtitleBoundaryCrossing(
                    frame: currentFrame,
                    isPlaying: isPlaying
                )
            logEditModeHighlightHandoffIfNeeded(
                previousSelectedID: selectedSubtitleIDBeforeSelectionSync,
                nextActiveID: nextID,
                projection: projection,
                currentFrame: currentFrame,
                selectionSyncPolicy: selectionSyncPolicy
            )
        }
        if localizesBoundaryVisualTransaction {
            playbackSyncDiagnostics.localizedBoundaryVisualTransactionCount += 1
            playbackSyncDiagnostics.localizedBoundarySegmentCountMax = max(
                playbackSyncDiagnostics.localizedBoundarySegmentCountMax,
                localizedBoundarySegmentCount
            )
        }
        guard shouldLogPlaybackActiveSubtitleSync(
            isBoundaryTransaction: isBoundaryTransaction,
            selectionSyncPolicy: selectionSyncPolicy
        ) else {
            return true
        }
        let boundaryTransactionOrdinal = playbackBoundaryTransactionIndex
        let boundaryTransactionID =
            "\(boundaryTransactionOrdinal):\(previousID?.uuidString ?? "none"):"
            + "\(nextID?.uuidString ?? "none")"
        let boundaryTransactionKind = c108BoundaryTransitionKind(
            previous: previousProjection,
            next: projection
        )
        playbackSyncDiagnostics.activeSubtitleSyncDiagnosticTotalCount += 1
        let syncDiagnosticOrdinal = playbackSyncDiagnostics.activeSubtitleSyncDiagnosticTotalCount
        let shouldLogActiveSubtitleSyncDiagnostic = shouldLogPlaybackActiveSubtitleSyncDiagnostic(
            ordinal: syncDiagnosticOrdinal,
            isBoundaryTransaction: isBoundaryTransaction
        )
        if shouldLogActiveSubtitleSyncDiagnostic {
            playbackSyncDiagnostics.activeSubtitleSyncDiagnosticFullPayloadCount += 1
        } else {
            playbackSyncDiagnostics.activeSubtitleSyncDiagnosticCompactPayloadCount += 1
        }
        logPlaybackActiveSubtitleSyncDiagnostic(
            currentFrame: currentFrame,
            nextID: nextID,
            previousID: previousID,
            projection: projection,
            previousProjection: previousProjection,
            selectionSyncPolicy: selectionSyncPolicy,
            localizesBoundaryVisualTransaction: localizesActiveSubtitleVisualTransaction,
            visualActiveSubtitlePublished: visualActiveSubtitlePublished,
            localizedBoundarySegmentCount: localizedBoundarySegmentCount,
            isBoundaryTransaction: isBoundaryTransaction,
            includesFullDiagnosticPayload: shouldLogActiveSubtitleSyncDiagnostic,
            boundaryTransactionID: boundaryTransactionID,
            boundaryTransactionKind: boundaryTransactionKind,
            projectionLookupElapsedMS: projectionLookupElapsedMS
        )
        return true
    }

    func playbackTimelineStateForActiveSubtitleSync() -> TimelineCache {
        guard isPlaying else {
            return timelineDerivedState()
        }
        guard timelineDragSession == nil,
              pendingPlaybackSelectionOverride == nil else {
            playbackTimelineCacheSnapshot = nil
            return timelineDerivedState()
        }
        if let snapshot = playbackTimelineCacheSnapshot {
            return snapshot
        }
        let snapshot = timelineDerivedState()
        playbackTimelineCacheSnapshot = snapshot
        return snapshot
    }

    func playbackActiveSubtitleProjection(
        currentFrame: Int,
        boundarySnapshot: PlaybackSubtitleSync.PlaybackBoundarySnapshot,
        fallbackIndex: FrameClockSegmentIndex
    ) -> (projection: FrameClockSegmentProjection?, lookupElapsedMS: Double) {
        let lookupStart = CACurrentMediaTime()
        let shouldUseBoundarySnapshot = isPlaying
            && timelineDragSession == nil
            && pendingPlaybackSelectionOverride == nil
            && !boundarySnapshot.isEmpty
        let projection: FrameClockSegmentProjection?
        playbackSyncDiagnostics.boundarySnapshotBoundaryCount = max(
            playbackSyncDiagnostics.boundarySnapshotBoundaryCount,
            boundarySnapshot.boundaryCount
        )
        if shouldUseBoundarySnapshot {
            projection = boundarySnapshot.activeSubtitleProjection(
                currentFrame: currentFrame,
                previousOrder: lastPlaybackActiveSubtitleProjection?.sourceOrder
            )
            playbackSyncDiagnostics.boundarySnapshotHitCount += 1
        } else {
            projection = PlaybackSubtitleSync.activeSubtitleProjection(
                in: fallbackIndex,
                currentFrame: currentFrame
            )
            if isPlaying {
                playbackSyncDiagnostics.boundarySnapshotMissCount += 1
            }
        }
        let lookupElapsedMS = max(0, (CACurrentMediaTime() - lookupStart) * 1_000)
        playbackSyncDiagnostics.boundarySnapshotLookupMSMax = max(
            playbackSyncDiagnostics.boundarySnapshotLookupMSMax,
            lookupElapsedMS
        )
        return (projection, lookupElapsedMS)
    }

    func shouldLogPlaybackActiveSubtitleSyncDiagnostic(
        ordinal: Int,
        isBoundaryTransaction: Bool
    ) -> Bool {
        guard isPlaying, isBoundaryTransaction else { return true }
        let stride = max(1, Self.playbackActiveSubtitleSyncDiagnosticSampleStride)
        return ordinal == 1 || ordinal.isMultiple(of: stride)
    }

    func logPlaybackActiveSubtitleSyncDiagnostic(
        currentFrame: Int,
        nextID: UUID?,
        previousID: UUID?,
        projection: FrameClockSegmentProjection?,
        previousProjection: FrameClockSegmentProjection?,
        selectionSyncPolicy: String,
        localizesBoundaryVisualTransaction: Bool,
        visualActiveSubtitlePublished: Bool,
        localizedBoundarySegmentCount: Int,
        isBoundaryTransaction: Bool,
        includesFullDiagnosticPayload: Bool,
        boundaryTransactionID: String,
        boundaryTransactionKind: String,
        projectionLookupElapsedMS: Double
    ) {
        if !includesFullDiagnosticPayload {
            var compactFields: [String: AutomationLogValue] = [
                "current_frame": .int(currentFrame),
                "is_playing": .bool(isPlaying),
                "c127_active_subtitle_sync_diagnostic_payload": .string("compact"),
                "c107b_selection_sync_policy": .string(selectionSyncPolicy),
                "is_c110_localized_boundary_visual_transaction_active": .bool(localizesBoundaryVisualTransaction),
                "c110_visual_active_subtitle_published": .bool(visualActiveSubtitlePublished),
                "c110_localized_boundary_segment_count": .int(
                    localizesBoundaryVisualTransaction ? localizedBoundarySegmentCount : 0
                ),
                "c110_video_state_whole_surface_invalidation_count": .int(
                    localizesBoundaryVisualTransaction ? 0 : (isBoundaryTransaction ? 1 : 0)
                ),
                "is_c111_playback_visual_active_subtitle_publish_suppressed": .bool(
                    localizesBoundaryVisualTransaction
                ),
                "c111_root_active_subtitle_publish_count": .int(0),
                "c111_root_active_subtitle_publish_suppressed_count": .int(
                    localizesBoundaryVisualTransaction ? 1 : 0
                ),
                "c111_visual_transaction_bus_publish_count": .int(
                    localizesBoundaryVisualTransaction && visualActiveSubtitlePublished ? 1 : 0
                ),
                "c111_snap_state": .string(
                    editorInterfaceSettings.enableMagnetSnapping ? "on" : "off"
                ),
                "c111_boundary_near_visual_transaction_count": .int(
                    localizesBoundaryVisualTransaction ? 1 : 0
                ),
                "is_c117_boundary_position_publish_reducer_active": .bool(isPlaying),
                "c117_boundary_position_publish_attempt_count": .int(isBoundaryTransaction ? 1 : 0),
                "c117_boundary_position_publish_owner_candidate": .string(
                    isBoundaryTransaction ? "boundary_publish_fanout" : "none"
                ),
                "status": .string(nextID == nil ? "none" : "ok")
            ]
            if localizesBoundaryVisualTransaction {
                compactFields["c110_boundary_visual_transaction_kind"] = .string(
                    boundaryTransactionKind
                )
                compactFields["c110_boundary_visual_transaction_cell_update_count"] = .int(
                    localizedBoundarySegmentCount
                )
                compactFields["c110_active_highlight_localized_update_count"] = .int(
                    localizedBoundarySegmentCount
                )
                compactFields["c110_active_highlight_previous_subtitle_id"] = .string(
                    previousID?.uuidString ?? ""
                )
                compactFields["c110_active_highlight_next_subtitle_id"] = .string(
                    nextID?.uuidString ?? ""
                )
            }
            if isBoundaryTransaction {
                compactFields["c108_boundary_crossing_index"] = .int(playbackBoundaryTransactionIndex)
                compactFields["c108_boundary_transaction_id"] = .string(boundaryTransactionID)
                compactFields["c108_transition_kind"] = .string(boundaryTransactionKind)
                if let previousProjection {
                    compactFields["c108_previous_index"] = .int(previousProjection.segment.index)
                }
                if let projection {
                    compactFields["c108_next_index"] = .int(projection.segment.index)
                }
            }
            logAutomation("playback_active_subtitle_synced", fields: compactFields)
            return
        }

        var fields: [String: AutomationLogValue] = [
            "current_frame": .int(currentFrame),
            "is_playing": .bool(isPlaying),
            "effective_enable_magnet_snapping": .bool(editorInterfaceSettings.enableMagnetSnapping),
            "c127_active_subtitle_sync_diagnostic_payload": .string(
                includesFullDiagnosticPayload ? "full" : "compact"
            ),
            "c107b_selection_sync_policy": .string(selectionSyncPolicy),
            "c107b_selected_subtitle_publish_deferred": .bool(
                selectionSyncPolicy == "deferred_playback"
                    || selectionSyncPolicy == "deferred_edit_follow"
            ),
            "is_c110_localized_boundary_visual_transaction_active": .bool(localizesBoundaryVisualTransaction),
            "c110_visual_active_subtitle_published": .bool(visualActiveSubtitlePublished),
            "c110_localized_boundary_segment_count": .int(localizesBoundaryVisualTransaction ? localizedBoundarySegmentCount : 0),
            "c110_boundary_video_state_publish_elided": .bool(localizesBoundaryVisualTransaction),
            "c110_video_state_whole_surface_invalidation_count": .int(localizesBoundaryVisualTransaction ? 0 : (isBoundaryTransaction ? 1 : 0)),
            "is_c111_playback_visual_active_subtitle_publish_suppressed": .bool(localizesBoundaryVisualTransaction),
            "c111_root_active_subtitle_publish_count": .int(0),
            "c111_root_active_subtitle_publish_suppressed_count": .int(localizesBoundaryVisualTransaction ? 1 : 0),
            "c111_visual_transaction_bus_publish_count": .int(localizesBoundaryVisualTransaction && visualActiveSubtitlePublished ? 1 : 0),
            "c111_snap_state": .string(editorInterfaceSettings.enableMagnetSnapping ? "on" : "off"),
            "c111_snap_tick_budget_ms": .double(projectionLookupElapsedMS),
            "c111_boundary_near_visual_transaction_count": .int(localizesBoundaryVisualTransaction ? 1 : 0),
            "is_c117_boundary_position_publish_reducer_active": .bool(isPlaying),
            "c117_boundary_position_publish_attempt_count": .int(isBoundaryTransaction ? 1 : 0),
            "c117_boundary_position_publish_suppression_window_ms": .double(
                Self.playbackBoundaryPositionPublishSuppressionWindow * 1_000
            ),
            "c117_boundary_position_publish_owner_candidate": .string(
                isBoundaryTransaction ? "boundary_publish_fanout" : "none"
            ),
            "status": .string(nextID == nil ? "none" : "ok")
        ]
        if localizesBoundaryVisualTransaction {
            fields["c110_boundary_visual_transaction_id"] = .string(boundaryTransactionID)
            fields["c110_boundary_visual_transaction_kind"] = .string(boundaryTransactionKind)
            fields["c110_boundary_visual_transaction_cell_update_count"] = .int(localizedBoundarySegmentCount)
            fields["c110_active_highlight_localized_update_count"] = .int(localizedBoundarySegmentCount)
            fields["c110_active_highlight_previous_subtitle_id"] = .string(previousID?.uuidString ?? "")
            fields["c110_active_highlight_next_subtitle_id"] = .string(nextID?.uuidString ?? "")
        }
        if let previousID {
            fields["previous_segment_id"] = .string(previousID.uuidString)
        }
        if let nextID {
            fields["next_segment_id"] = .string(nextID.uuidString)
        }
        if includesFullDiagnosticPayload {
            fields["effective_magnet_snapping_strength_step"] = .int(
                editorInterfaceSettings.magnetSnappingStrengthStep
            )
        }
        if includesFullDiagnosticPayload,
           let nextID,
           let projection {
            fields["segment_id"] = .string(nextID.uuidString)
            fields["index"] = .int(projection.segment.index)
            fields["start_frame"] = .int(projection.lowerBound)
            fields["end_frame"] = .int(projection.upperBound)
        }
        if isBoundaryTransaction {
            fields["c108_boundary_crossing_index"] = .int(playbackBoundaryTransactionIndex)
            fields["c108_boundary_transaction_id"] = .string(boundaryTransactionID)
            fields["c108_boundary_frame"] = .int(projection?.lowerBound ?? currentFrame)
            if let lowerBound = projection?.lowerBound {
                fields["c108_boundary_delta_frames"] = .int(currentFrame - lowerBound)
            }
            if let previousProjection {
                fields["c108_previous_index"] = .int(previousProjection.segment.index)
                fields["c108_previous_start_frame"] = .int(previousProjection.lowerBound)
                fields["c108_previous_end_frame"] = .int(previousProjection.upperBound)
                fields["c108_previous_is_gap"] = .bool(previousProjection.segment.isGap)
            }
            if let projection {
                fields["c108_next_index"] = .int(projection.segment.index)
                fields["c108_next_start_frame"] = .int(projection.lowerBound)
                fields["c108_next_end_frame"] = .int(projection.upperBound)
                fields["c108_next_is_gap"] = .bool(projection.segment.isGap)
            }
            fields["c108_transition_kind"] = .string(boundaryTransactionKind)
        }
        logAutomation("playback_active_subtitle_synced", fields: fields)
    }

    func c108BoundaryTransitionKind(
        previous: FrameClockSegmentProjection?,
        next: FrameClockSegmentProjection?
    ) -> String {
        switch (previous?.segment.isGap, next?.segment.isGap) {
        case (.some(true), .some(true)):
            return "gap_to_gap"
        case (.some(true), .some(false)):
            return "gap_to_subtitle"
        case (.some(false), .some(true)):
            return "subtitle_to_gap"
        case (.some(false), .some(false)):
            return "subtitle_to_subtitle"
        case (.some(_), .none):
            return "segment_to_none"
        case (.none, .some(true)):
            return "none_to_gap"
        case (.none, .some(false)):
            return "none_to_subtitle"
        case (.none, .none):
            return "none_to_none"
        }
    }

    var playbackSelectionSyncReferenceID: UUID? {
        pendingPlaybackSelectionSyncID ?? selectedSubtitleID
    }

    var shouldDeferPlaybackSelectionSync: Bool {
        isPlaying
            && pendingPlaybackSelectionOverride == nil
            && !isSelectedSubtitleLoopPlaybackActive
            && !playbackEditingSessionSelectionFollowActive
    }

    func shouldLogPlaybackActiveSubtitleSync(
        isBoundaryTransaction: Bool,
        selectionSyncPolicy: String
    ) -> Bool {
        PlaybackActiveSubtitleSyncDiagnosticPolicy.shouldLog(
            isInteractionActive:
                BackgroundAnalysisInteractionGate.shared.isInteractionActive
                || isTimelineNavigationSubtitleSelectionDeferralActive,
            isBoundaryTransaction: isBoundaryTransaction,
            isPlaying: isPlaying,
            selectionSyncPolicy: selectionSyncPolicy
        )
    }

    @discardableResult
    func syncPlaybackSelectionForActiveSubtitleIfNeeded(
        nextID: UUID?,
        projection: FrameClockSegmentProjection?,
        currentFrame: Int
    ) -> String {
        let playbackSelectionID = selectionIDForPlaybackSync(nextID: nextID, currentFrame: currentFrame)
        let selectionID = projection?.segment.isGap == true ? nil : playbackSelectionID
        guard shouldDeferPlaybackSelectionSync else {
            return applyPlaybackSelectionSyncIfNeeded(selectionID)
        }

        return deferPlaybackSelectionSyncIfNeeded(selectionID)
    }

    /// Edit-mode playback highlight-handoff diagnostics (owner directive):
    /// one automation row per playback boundary crossing while an edit-session
    /// playback is active, so device sessions can prove whether the
    /// strip/editor highlight handed off (`moved`/`cleared`) or wrongly held
    /// on the edit-cursor segment (`held`). Boundary transitions only — never
    /// per-tick.
    func logEditModeHighlightHandoffIfNeeded(
        previousSelectedID: UUID?,
        nextActiveID: UUID?,
        projection: FrameClockSegmentProjection?,
        currentFrame: Int,
        selectionSyncPolicy: String
    ) {
        guard playbackEditingSessionSelectionFollowActive, isPlaying else { return }
        // The live target is pending while playing (committed on stop).
        let selectedAfterHandoff = playbackSelectionSyncReferenceID
        let handoffAction: String
        if selectedAfterHandoff == previousSelectedID {
            handoffAction = "held"
        } else if selectedAfterHandoff == nil {
            handoffAction = "cleared"
        } else {
            handoffAction = "moved"
        }
        let fps = max(videoState.normalizedFPS, 1)
        let boundaryFrame = projection?.lowerBound ?? currentFrame
        let elapsedMS = FrameTimeQuantizer.time(
            for: max(0, currentFrame - boundaryFrame),
            fps: fps
        ) * 1_000
        logAutomation(
            "edit_mode_highlight_handoff",
            fields: [
                "previous_selected_id_present": .bool(previousSelectedID != nil),
                "previous_selected_id": .string(previousSelectedID?.uuidString ?? ""),
                "next_active_id_present": .bool(nextActiveID != nil),
                "next_active_id": .string(nextActiveID?.uuidString ?? ""),
                "selected_after_handoff_id": .string(selectedAfterHandoff?.uuidString ?? ""),
                "handoff_action": .string(handoffAction),
                // The model cannot observe UIKit keyboard frames. While the
                // edit-session playback flag is armed, the keyboard is retained
                // by contract: this playback route is only taken from a live
                // editing session and the view's playback selection handler
                // keeps keyboard retention active without moving the typing
                // target.
                "keyboard_visible": .bool(true),
                "keyboard_visible_source": .string("editing_session_retention_contract"),
                "elapsed_ms": .double((elapsedMS * 100).rounded() / 100),
                "boundary_frame": .int(boundaryFrame),
                "current_frame": .int(currentFrame),
                "selection_sync_policy": .string(selectionSyncPolicy),
                "status": .string("ok")
            ]
        )
    }

    @discardableResult
    func deferPlaybackSelectionSyncIfNeeded(_ selectionID: UUID?) -> String {
        guard selectedSubtitleID != selectionID else {
            pendingPlaybackSelectionSyncID = nil
            return "unchanged"
        }
        guard pendingPlaybackSelectionSyncID != selectionID else {
            return "deferred_playback"
        }
        pendingPlaybackSelectionSyncID = selectionID
        playbackSyncDiagnostics.deferredSelectedSubtitleChangeCount += 1
        return "deferred_playback"
    }

    @discardableResult
    func applyPlaybackSelectionSyncIfNeeded(_ selectionID: UUID?) -> String {
        guard selectedSubtitleID != selectionID else {
            pendingPlaybackSelectionSyncID = nil
            return "unchanged"
        }
        // D3: during an intermediate global-canvas overview drag tick the
        // active-subtitle selection is a deferred-until-release root publish.
        // Do not publish and do not arm the playback pending mechanism (no
        // cross-tick state) — the release tick republishes the final selection
        // once through the normal path with the flag cleared. Projection and
        // marker bookkeeping in `syncPlaybackActiveSubtitleIfNeeded` still runs.
        // rev428: the gesture-persistent computed gate also suppresses delayed
        // async time-observer callbacks that reach here after the synchronous
        // tick's defer already cleared the per-call flag.
        if shouldDeferGlobalCanvasOverviewSelectionPublication
            || shouldDeferTimelineNavigationSubtitleSelectionPublication {
            #if DEBUG
            editingLatencyOverviewDeferredSelectionSuppressedCount += 1
            #endif
            return isGlobalCanvasOverviewSelectionDeferralActive
                ? "deferred_global_canvas_overview"
                : "deferred_timeline_navigation"
        }
        guard shouldDeferPlaybackSelectionSync else {
            if playbackEditingSessionSelectionFollowActive,
               isPlaying,
               !isSelectedSubtitleLoopPlaybackActive,
               pendingPlaybackSelectionOverride == nil {
                return deferEditingSessionPlaybackSelectionSync(selectionID)
            }
            selectedSubtitleID = selectionID
            pendingPlaybackSelectionSyncID = nil
            playbackSyncDiagnostics.selectedSubtitlePublishCount += 1
            return "immediate"
        }
        return deferPlaybackSelectionSyncIfNeeded(selectionID)
    }

    /// PLB928R249: edit-session playback used to publish `selectedSubtitleID`
    /// at every boundary, and each root publish re-evaluated the whole
    /// ContentView (130-280 ms per boundary on iPad). The strip, editor row
    /// and overlay highlights already ride the visual transaction bus, so the
    /// edit-cursor row is released once at the first crossing (the same nil
    /// state a gap already produced) and the live target is kept pending. The
    /// stop flush commits it before `isPlaying` turns false, so the paused
    /// selection equals the one the immediate policy produced.
    private func deferEditingSessionPlaybackSelectionSync(_ selectionID: UUID?) -> String {
        if selectedSubtitleID != nil {
            selectedSubtitleID = nil
            playbackSyncDiagnostics.selectedSubtitlePublishCount += 1
        }
        // Assigned after the release: the `selectedSubtitleID` didSet clears
        // the pending ID when the selection changes.
        if pendingPlaybackSelectionSyncID != selectionID {
            pendingPlaybackSelectionSyncID = selectionID
            playbackSyncDiagnostics.deferredSelectedSubtitleChangeCount += 1
        }
        return "deferred_edit_follow"
    }

    private func commitEditingSessionPlaybackSelectionImmediately() {
        let target = pendingPlaybackSelectionSyncID
        pendingPlaybackSelectionSyncID = nil
        if selectedSubtitleID != target {
            selectedSubtitleID = target
            playbackSyncDiagnostics.selectedSubtitlePublishCount += 1
        }
    }

    func flushDeferredPlaybackSelectionSyncIfNeeded(reason: String) {
        guard pendingPlaybackSelectionSyncID != nil else { return }
        let index = nleTimelineDisplay.isCompressed
            ? timelineSubtitleFrameIndexOnDrawnTimeline
            : timelineSubtitleFrameIndex
        let projection = PlaybackSubtitleSync.activeSubtitleProjection(
            in: index,
            currentFrame: silentVideoState.currentFrame
        )
        let selectionID = selectionIDForPlaybackSync(
            nextID: projection?.id,
            currentFrame: silentVideoState.currentFrame
        )
        pendingPlaybackSelectionSyncID = nil
        if selectedSubtitleID != selectionID {
            selectedSubtitleID = selectionID
            playbackSyncDiagnostics.selectedSubtitlePublishCount += 1
        }
        logAutomation(
            "playback_deferred_selected_subtitle_sync_flushed",
            fields: [
                "reason": .string(reason),
                "current_frame": .int(silentVideoState.currentFrame),
                "selected_subtitle_id": .string(selectionID?.uuidString ?? ""),
                "status": .string("ok")
            ]
        )
    }

    func armPlaybackSelectionOverride(
        for segmentID: UUID,
        expectedFrameRange: ClosedRange<Int>
    ) {
        pendingPlaybackSelectionOverride = PendingPlaybackSelectionOverride(
            segmentID: segmentID,
            expectedFrameRange: expectedFrameRange,
            expiresUptime: ProcessInfo.processInfo.systemUptime + 0.9
        )
    }

    private func selectionIDForPlaybackSync(
        nextID: UUID?,
        currentFrame: Int
    ) -> UUID? {
        guard let override = pendingPlaybackSelectionOverride else {
            return nextID
        }

        let now = ProcessInfo.processInfo.systemUptime
        let overrideExpired = now > override.expiresUptime
        let playbackReachedOverride = nextID == override.segmentID && override.contains(frame: currentFrame)
        let viewModelStateAlreadyReachedOverride = override.contains(frame: videoState.currentFrame)

        if selectedSubtitleID != override.segmentID || overrideExpired {
            pendingPlaybackSelectionOverride = nil
            return nextID
        }

        if playbackReachedOverride && viewModelStateAlreadyReachedOverride {
            pendingPlaybackSelectionOverride = nil
            return nextID
        }

        return override.segmentID
    }

}
