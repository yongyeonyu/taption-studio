import Foundation

struct SubtitleEditModeNavigationIndex: Equatable {
    private(set) var orderedIDs: [UUID] = []
    private var indexByID: [UUID: Int] = [:]
    private var centerFrameByID: [UUID: Int] = [:]
    private var gapIDs: Set<UUID> = []

    init() {}

    init(subtitles: [SubtitleSegment], fps: Double, includesGaps: Bool = true) {
        let navigableSubtitles = includesGaps ? subtitles : subtitles.filter { !$0.isGap }
        orderedIDs = navigableSubtitles.map(\.id)
        indexByID = Dictionary(uniqueKeysWithValues: orderedIDs.enumerated().map { index, id in
            (id, index)
        })
        centerFrameByID = Dictionary(uniqueKeysWithValues: navigableSubtitles.map { segment in
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            let duration = max(0, range.upperBound - range.lowerBound)
            return (segment.id, range.lowerBound + duration / 2)
        })
        gapIDs = Set(subtitles.filter(\.isGap).map(\.id))
    }

    var isEmpty: Bool {
        orderedIDs.isEmpty
    }

    func contains(_ segmentID: UUID) -> Bool {
        indexByID[segmentID] != nil
    }

    func isGap(_ segmentID: UUID) -> Bool {
        gapIDs.contains(segmentID)
    }

    func centerFrame(for segmentID: UUID) -> Int? {
        centerFrameByID[segmentID]
    }

    func adjacentID(
        from currentID: UUID,
        direction: KeyboardNavigationOverlayVerticalDirection
    ) -> UUID? {
        guard let currentIndex = indexByID[currentID] else {
            return nil
        }
        let targetIndex: Int
        switch direction {
        case .up:
            targetIndex = currentIndex - 1
        case .down:
            targetIndex = currentIndex + 1
        }
        guard orderedIDs.indices.contains(targetIndex) else {
            return nil
        }
        return orderedIDs[targetIndex]
    }
}

enum SubtitleEditModeCoordinator {
    static let deferredFocusDelayNanoseconds: UInt64 = 70_000_000

    static func navigationIndex(
        subtitles: [SubtitleSegment],
        fps: Double,
        includesGaps: Bool = true
    ) -> SubtitleEditModeNavigationIndex {
        SubtitleEditModeNavigationIndex(
            subtitles: subtitles,
            fps: fps,
            includesGaps: includesGaps
        )
    }
}

extension EditorCanvasView {
    func beginNormalSubtitleEditTextFocus(to segmentID: UUID, isGap: Bool) {
        cancelDeferredSubtitleEditTextFocus()
        subtitleEditTextFocusTargetID = isGap ? nil : segmentID
    }

    func cancelDeferredSubtitleEditTextFocus() {
        pendingSubtitleEditTextFocusTask?.cancel()
        pendingSubtitleEditTextFocusTask = nil
    }

    func cancelDeferredSubtitleEditTextFocusForExplicitKeyboardHide() {
        let hadDeferredFocus =
            pendingSubtitleEditTextFocusTask != nil || subtitleEditTextFocusTargetID != nil
        pendingSubtitleEditTextFocusTask?.cancel()
        pendingSubtitleEditTextFocusTask = nil
        subtitleEditTextFocusTargetID = nil
        guard hadDeferredFocus else {
            return
        }
        logEditorInteractionTrace(
            action: "text_focus",
            phase: "cancelled_deferred_focus_for_explicit_hide",
            source: "timeline",
            fields: [
                "has_pending_explicit_keyboard_hide": .bool(
                    textInputNavigationController.hasPendingExplicitKeyboardHide
                )
            ],
            flush: true
        )
    }

    @discardableResult
    func applySubtitleEditModeVerticalNavigation(
        _ direction: KeyboardNavigationOverlayVerticalDirection
    ) -> Bool {
        beginKeyboardNavigationInteraction()
        let subtitles = subtitleEditModeNavigationSubtitles
        let index = SubtitleEditModeCoordinator.navigationIndex(
            subtitles: subtitles,
            fps: videoState.normalizedFPS,
            includesGaps: false
        )
        guard let currentID = textInputNavigationController.keyboardNavigationCurrentSegmentID(
            fallback: editingTimelineSubtitleID ?? editingSubtitleEditorID ?? selectedSubtitleID ?? activeSubtitleID
        ),
        let targetID = index.adjacentID(from: currentID, direction: direction) else {
            textInputNavigationController.endKeyboardNavigationInteraction()
            return false
        }

        textInputNavigationController.beginFastVerticalNavigation(
            to: targetID,
            from: currentID
        )
        cancelDeferredSubtitleEditTextFocus()
        subtitleEditTextFocusTargetID = nil
        editorMode = .editingTimeline(segmentID: targetID)
        if index.isGap(targetID) {
            textInputNavigationController.armKeyboardRetentionInput(for: targetID)
        } else {
            requestImmediateSubtitleEditTextFocus(to: targetID)
        }
        cancelVoiceInputPanels()
        subtitleEditorScrollFollowSource = .keyboardNavigation
        timelineNavigationFocusFrame = index.centerFrame(for: targetID)
            ?? selectionCenterFrame(for: targetID)
        // Keep fast vertical navigation aligned with the older inline-edit
        // contract: special next/previous should move the playback anchor with
        // the selected segment so follow-up scrubs do not start from stale
        // player time.
        onSelectSubtitleWithPlayhead(targetID, nil)
        let targetSegment = subtitles.first { $0.id == targetID }
        let targetFrameRange = targetSegment.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: videoState.normalizedFPS)
        }
        var selectionTraceFields: [String: AutomationLogValue] = [
            "new_selected_subtitle_id": .string(targetID.uuidString),
            "is_fast_navigation_focus_target": .bool(true),
            "is_existing_editing_target": .bool(true),
            "cleared_stale_pending_transfer": .bool(false),
            "stale_pending_transfer_id": .string(""),
            "selected_segment_is_gap": .bool(index.isGap(targetID))
        ]
        selectionTraceFields.merge(
            AutomationLogger.segmentFields(
                prefix: "selected_segment",
                segment: targetSegment,
                fps: videoState.normalizedFPS
            ),
            uniquingKeysWith: { _, new in new }
        )
        if let targetFrameRange {
            selectionTraceFields["video_current_frame"] = .int(targetFrameRange.lowerBound)
        }
        logEditorInteractionTrace(
            action: "selected_subtitle_change",
            phase: "applied_existing_editing_target",
            source: "keyboard_navigation",
            fields: selectionTraceFields,
            flush: true
        )
        timelineSelectionFollowBehavior = .center
        timelineSelectionFocusToken = "subtitle-edit-vertical-nav:\(targetID.uuidString):\(UUID().uuidString)"
        ensureVisibleTimelineContextForVerticalSubtitleNavigation()
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        activeSubtitleSelectionMove = nil
        return true
    }

    private func ensureVisibleTimelineContextForVerticalSubtitleNavigation() {
        guard timelineZoomState.isFitToView else { return }
        let fallbackDuration = Double(max(timelineTotalFrames, 1)) / max(videoState.normalizedFPS, 0.001)
        let totalDuration = videoState.duration > 0 ? videoState.duration : fallbackDuration
        guard totalDuration > 8 else { return }
        timelineZoomState.setVisibleDuration(seconds: 8, totalDuration: totalDuration)
    }

    private var subtitleEditModeNavigationSubtitles: [SubtitleSegment] {
        timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
    }

    private func requestImmediateSubtitleEditTextFocus(to segmentID: UUID) {
        guard !textInputNavigationController.hasPendingExplicitKeyboardHide else {
            logEditorInteractionTrace(
                action: "text_focus",
                phase: "cancelled_deferred_focus_for_explicit_hide",
                source: "timeline",
                fields: [
                    "target_segment_id": .string(segmentID.uuidString),
                    "request_stage": .string("immediate")
                ],
                flush: true
            )
            return
        }
        textInputNavigationController.prepareFastNavigationFocusAcquisition(to: segmentID)
        subtitleEditTextFocusTargetID = segmentID
        scheduleDeferredSubtitleEditTextFocus(to: segmentID)
    }

    private func scheduleDeferredSubtitleEditTextFocus(to segmentID: UUID) {
        pendingSubtitleEditTextFocusTask?.cancel()
        pendingSubtitleEditTextFocusTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: SubtitleEditModeCoordinator.deferredFocusDelayNanoseconds)
            guard !Task.isCancelled,
                  editingTimelineSubtitleID == segmentID,
                  !textInputNavigationController.hasPendingExplicitKeyboardHide else {
                if textInputNavigationController.hasPendingExplicitKeyboardHide {
                    subtitleEditTextFocusTargetID = nil
                    logEditorInteractionTrace(
                        action: "text_focus",
                        phase: "cancelled_deferred_focus_for_explicit_hide",
                        source: "timeline",
                        fields: [
                            "target_segment_id": .string(segmentID.uuidString),
                            "request_stage": .string("before_rearm")
                        ],
                        flush: true
                    )
                }
                return
            }
            guard !textInputNavigationController.hasActiveTextInputRegistration(
                mode: .timeline,
                segmentID: segmentID
            ) else {
                pendingSubtitleEditTextFocusTask = nil
                return
            }
            textInputNavigationController.prepareFastNavigationFocusAcquisition(to: segmentID)
            subtitleEditTextFocusTargetID = nil
            await Task.yield()
            guard !Task.isCancelled,
                  editingTimelineSubtitleID == segmentID,
                  !textInputNavigationController.hasPendingExplicitKeyboardHide else {
                if textInputNavigationController.hasPendingExplicitKeyboardHide {
                    subtitleEditTextFocusTargetID = nil
                    logEditorInteractionTrace(
                        action: "text_focus",
                        phase: "cancelled_deferred_focus_for_explicit_hide",
                        source: "timeline",
                        fields: [
                            "target_segment_id": .string(segmentID.uuidString),
                            "request_stage": .string("after_yield")
                        ],
                        flush: true
                    )
                }
                return
            }
            subtitleEditTextFocusTargetID = segmentID
            pendingSubtitleEditTextFocusTask = nil
        }
    }
}
