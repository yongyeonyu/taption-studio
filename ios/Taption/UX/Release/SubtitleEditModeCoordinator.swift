import CoreGraphics
import Foundation
import SwiftUI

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
    // A pencil entry rebuilds the landscape edit layout more than once while
    // the software-keyboard surface is being installed. Keep the retry window
    // bounded, but long enough to reach the stable subtitle-editor row.
    static let subtitleEditorFocusMaximumAttempts = 8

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

struct SubtitleEditModeSegmentPan {
    static let interactionSource = "subtitle_frame_track_segment_pan"
    static let fixedHorizontalMultiplier: CGFloat = 1

    struct Anchor: Equatable {
        let frame: Int
        let x: CGFloat
    }

    static func targetFrame(
        anchor: Anchor,
        locationX: CGFloat,
        viewportWidth: CGFloat,
        zoomScale: Double,
        totalFrames: Int,
        sensitivity: CGFloat,
        horizontalMultiplier: CGFloat
    ) -> Int {
        let resolvedTotalFrames = max(totalFrames, 1)
        let dampenedScale = pow(max(CGFloat(zoomScale), TimelineZoomState.fitScale), 0.75)
        let frameDelta = CGFloat(resolvedTotalFrames)
            * TimelineTrackpadPanDirection.navigationFractionDelta(
                forTouchTranslation: locationX - anchor.x,
                touchWidth: max(1, viewportWidth) * dampenedScale,
                sensitivity: sensitivity
                    * horizontalMultiplier
                    * zoomSensitivityMultiplier(for: zoomScale)
            )
        return FrameClockSync.clampedFrame(
            anchor.frame + Int(frameDelta.rounded()),
            totalFrames: resolvedTotalFrames
        )
    }

    static func zoomSensitivityMultiplier(for zoomScale: Double) -> CGFloat {
        let minScale = TimelineZoomState.fitScale
        let maxScale = TimelineZoomState.maximumScale
        let currentScale = max(minScale, min(maxScale, CGFloat(zoomScale)))

        let logMin = log(minScale)
        let logMax = log(maxScale)
        let logCurrent = log(currentScale)
        let progress = logMax > logMin ? (logCurrent - logMin) / (logMax - logMin) : 0.0

        let maxFactor: CGFloat = 1.8
        let minFactor: CGFloat = 1.0
        return minFactor + (maxFactor - minFactor) * CGFloat(1.0 - progress)
    }
}

extension EditorCanvasView {
    func beginNormalSubtitleEditTextFocus(to segmentID: UUID, isGap: Bool) {
        let _ = logKeyboardLifecycleFunction()
        cancelDeferredSubtitleEditTextFocus()
        subtitleEditTextFocusTargetID = isGap ? nil : segmentID
    }

    func cancelDeferredSubtitleEditTextFocus() {
        let _ = logKeyboardLifecycleFunction()
        pendingSubtitleEditTextFocusTask?.cancel()
        pendingSubtitleEditTextFocusTask = nil
        pendingBoundaryJumpFocusTask?.cancel()
        pendingBoundaryJumpFocusTask = nil
    }

    func cancelDeferredSubtitleEditTextFocusForExplicitKeyboardHide() {
        let _ = logKeyboardLifecycleFunction()
        let hadDeferredFocus =
            pendingSubtitleEditTextFocusTask != nil || subtitleEditTextFocusTargetID != nil
        pendingSubtitleEditTextFocusTask?.cancel()
        pendingSubtitleEditTextFocusTask = nil
        pendingBoundaryJumpFocusTask?.cancel()
        pendingBoundaryJumpFocusTask = nil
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
        _ direction: KeyboardNavigationOverlayVerticalDirection,
        includesGaps: Bool = false,
        preferredFrameForTarget: ((SubtitleSegment, ClosedRange<Int>) -> Int?)? = nil,
        setsExplicitCaretOffset: Bool = false,
        preferredCaretUTF16Offset: Int? = nil
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        guard editorMode.activeEditingSession != nil else { return false }
        beginKeyboardNavigationInteraction()
        let subtitles = subtitleEditModeNavigationSubtitles
        let index = SubtitleEditModeCoordinator.navigationIndex(
            subtitles: subtitles,
            fps: videoState.normalizedFPS,
            includesGaps: includesGaps
        )
        guard let currentID = textInputNavigationController.keyboardNavigationCurrentSegmentID(
            fallback: editingTimelineSubtitleID ?? editingSubtitleEditorID ?? selectedSubtitleID ?? activeSubtitleID
        ),
        let targetID = index.adjacentID(from: currentID, direction: direction) else {
            textInputNavigationController.endKeyboardNavigationInteraction()
            return false
        }

        let targetSurface = editorMode.activeEditingSession?.surface
        let usesSubtitleEditorSurface = targetSurface == .subtitleEditor
        let nextMode: EditorMode = usesSubtitleEditorSurface
            ? .editingSubtitleEditor(segmentID: targetID)
            : .editingTimeline(segmentID: targetID)

        textInputNavigationController.beginFastVerticalNavigation(
            to: targetID,
            from: currentID
        )
        cancelDeferredSubtitleEditTextFocus()
        subtitleEditTextFocusTargetID = nil
        guard editorModeTransitionStore.retargetEditing(
            nextMode,
            trigger: .sessionContinuation
        ) else {
            textInputNavigationController.endKeyboardNavigationInteraction()
            return false
        }
        if index.isGap(targetID) {
            textInputNavigationController.armKeyboardRetentionInput(for: targetID)
        } else {
            if setsExplicitCaretOffset {
                textInputNavigationController.requestDocumentEndCaretOnNextFocus(
                    for: targetID,
                    utf16Offset: preferredCaretUTF16Offset
                )
            }
            if usesSubtitleEditorSurface {
                textInputNavigationController.prepareFastNavigationFocusAcquisition(to: targetID)
                subtitleEditTextFocusTargetID = targetID
                scheduleDeferredSubtitleEditorTextFocus(to: targetID, initialDelayNanoseconds: 0)
            } else {
                requestImmediateSubtitleEditTextFocus(to: targetID)
            }
        }
        cancelVoiceInputPanels()
        subtitleEditorScrollFollowSource = .keyboardNavigation
        timelineNavigationFocusFrame = index.centerFrame(for: targetID)
            ?? selectionCenterFrame(for: targetID)
        let preferredFrame: Int?
        if let preferredFrameForTarget,
           let targetSegment = subtitles.first(where: { $0.id == targetID }) {
            let range = FrameClockSync.segmentFrameRange(
                for: targetSegment,
                fps: videoState.normalizedFPS
            )
            preferredFrame = preferredFrameForTarget(targetSegment, range)
        } else {
            preferredFrame = nil
        }
        // Keep fast vertical navigation aligned with the older inline-edit
        // contract: special next/previous should move the playback anchor with
        // the selected segment so follow-up scrubs do not start from stale
        // player time.
        onSelectSubtitleWithPlayhead(targetID, preferredFrame)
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
        let visibleSeconds = editorInterfaceSettings.zoomWindowDurationSeconds
        guard totalDuration > visibleSeconds else { return }
        timelineZoomState.setVisibleDuration(seconds: visibleSeconds, totalDuration: totalDuration)
    }

    private var subtitleEditModeNavigationSubtitles: [SubtitleSegment] {
        timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
    }

    private func requestImmediateSubtitleEditTextFocus(to segmentID: UUID) {
        let _ = logKeyboardLifecycleFunction()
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
        logEditorInteractionTrace(
            action: "text_focus",
            phase: "keyboard_edit_entry_requested",
            source: "timeline",
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "request_stage": .string("immediate")
            ],
            flush: true
        )
        textInputNavigationController.prepareFastNavigationFocusAcquisition(to: segmentID)
        subtitleEditTextFocusTargetID = segmentID
        scheduleDeferredSubtitleEditTextFocus(to: segmentID)
    }

    func scheduleDeferredSubtitleEditorTextFocus(
        to segmentID: UUID,
        initialDelayNanoseconds: UInt64? = nil
    ) {
        let _ = logKeyboardLifecycleFunction()
        pendingSubtitleEditTextFocusTask?.cancel()
        logEditorInteractionTrace(
            action: "text_focus",
            phase: "focus_acquisition_scheduled",
            source: "subtitle_editor",
            fields: ["target_segment_id": .string(segmentID.uuidString)],
            flush: true
        )
        pendingSubtitleEditTextFocusTask = Task { @MainActor in
            for attempt in 1...SubtitleEditModeCoordinator.subtitleEditorFocusMaximumAttempts {
                let delay = attempt == 1
                    ? (initialDelayNanoseconds
                        ?? SubtitleEditModeCoordinator.deferredFocusDelayNanoseconds)
                    : SubtitleEditModeCoordinator.deferredFocusDelayNanoseconds
                if delay == 0 {
                    await Task.yield()
                } else {
                    try? await Task.sleep(nanoseconds: delay)
                }
                guard !Task.isCancelled,
                      editingSubtitleEditorID == segmentID,
                      !textInputNavigationController.isExplicitKeyboardHideSuppressionActive else {
                    if textInputNavigationController.isExplicitKeyboardHideSuppressionActive {
                        subtitleEditTextFocusTargetID = nil
                        logEditorInteractionTrace(
                            action: "text_focus",
                            phase: "cancelled_deferred_focus_for_explicit_hide",
                            source: "subtitle_editor",
                            fields: [
                                "target_segment_id": .string(segmentID.uuidString),
                                "request_stage": .string("layout_retry"),
                                "attempt": .int(attempt)
                            ],
                            flush: true
                        )
                    }
                    return
                }
                let hasActiveSubtitleEditorRegistration =
                    textInputNavigationController.hasActiveTextInputRegistration(
                        mode: .subtitleEditor,
                        segmentID: segmentID
                    )
                if hasActiveSubtitleEditorRegistration,
                   textInputNavigationController.hasFocusedTextInputRegistration {
                    pendingSubtitleEditTextFocusTask = nil
                    logEditorInteractionTrace(
                        action: "text_focus",
                        phase: "focus_acquisition_confirmed",
                        source: "subtitle_editor",
                        fields: [
                            "target_segment_id": .string(segmentID.uuidString),
                            "attempt": .int(attempt)
                        ],
                        flush: true
                    )
                    return
                }

                // Keep the requested target stable while SwiftUI centers and
                // materializes the row. The row seeds its local focus binding
                // from this UUID, and the UIKit coordinator owns delayed window
                // attachment retries. Clearing the UUID every 70 ms dismantled
                // that UIView before its first 80 ms responder retry.
                subtitleEditTextFocusTargetID = segmentID
                logEditorInteractionTrace(
                    action: "text_focus",
                    phase: "focus_target_retained_until_registration",
                    source: "subtitle_editor",
                    fields: [
                        "target_segment_id": .string(segmentID.uuidString),
                        "attempt": .int(attempt),
                        "had_active_registration": .bool(hasActiveSubtitleEditorRegistration)
                    ],
                    flush: true
                )
            }
            logEditorInteractionTrace(
                action: "text_focus",
                phase: "focus_acquisition_retry_exhausted",
                source: "subtitle_editor",
                fields: ["target_segment_id": .string(segmentID.uuidString)],
                flush: true
            )
            pendingSubtitleEditTextFocusTask = nil
        }
    }

    func scheduleDeferredSubtitleEditTextFocus(
        to segmentID: UUID,
        initialDelayNanoseconds: UInt64? = nil
    ) {
        let _ = logKeyboardLifecycleFunction()
        pendingSubtitleEditTextFocusTask?.cancel()
        logEditorInteractionTrace(
            action: "text_focus",
            phase: "focus_acquisition_scheduled",
            source: "timeline",
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "initial_delay_ms": .int(
                    Int((initialDelayNanoseconds ?? SubtitleEditModeCoordinator.deferredFocusDelayNanoseconds) / 1_000_000)
                )
            ],
            flush: true
        )
        pendingSubtitleEditTextFocusTask = Task { @MainActor in
            let delay = initialDelayNanoseconds
                ?? SubtitleEditModeCoordinator.deferredFocusDelayNanoseconds
            if delay == 0 {
                await Task.yield()
            } else {
                try? await Task.sleep(nanoseconds: delay)
            }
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
            let hasActiveTimelineRegistration = textInputNavigationController.hasActiveTextInputRegistration(
                mode: .timeline,
                segmentID: segmentID
            )
            if hasActiveTimelineRegistration,
               textInputNavigationController.hasFocusedTextInputRegistration {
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

extension SubtitleFrameTrackView {
    func beginSubtitleEditModeSegmentPan(
        at location: CGPoint,
        totalFrames: Int
    ) {
        PerformanceInteractionIntervalRecorder.shared.begin(
            .navigation,
            source: SubtitleEditModeSegmentPan.interactionSource
        )
        callbacks.onUserNavigationStarted()
        context.viewportState.wrappedValue.releasePlaybackFollow()
        editModeSegmentPanLastFrame = nil
        editModeSegmentPanAnchor = SubtitleEditModeSegmentPan.Anchor(
            frame: FrameClockSync.clampedFrame(
                context.videoState.currentFrame,
                totalFrames: max(totalFrames, 1)
            ),
            x: location.x
        )
    }

    func updateSubtitleEditModeSegmentPan(
        at location: CGPoint,
        finished: Bool,
        layout: TimelineViewportLayout,
        totalFrames: Int
    ) {
        let resolvedTotalFrames = max(totalFrames, 1)
        let anchor = editModeSegmentPanAnchor ?? SubtitleEditModeSegmentPan.Anchor(
            frame: FrameClockSync.clampedFrame(
                context.videoState.currentFrame,
                totalFrames: resolvedTotalFrames
            ),
            x: location.x
        )
        if editModeSegmentPanAnchor == nil {
            editModeSegmentPanAnchor = anchor
        }
        let targetFrame = SubtitleEditModeSegmentPan.targetFrame(
            anchor: anchor,
            locationX: location.x,
            viewportWidth: layout.viewportWidth,
            zoomScale: context.zoomState.wrappedValue.scale,
            totalFrames: resolvedTotalFrames,
            sensitivity: TimelineTrackpadView.globalCanvasPanSensitivity,
            // A subtitle body is a direct frame-navigation surface. Keep its
            // response at x1 even when the touch-widget multiplier is tuned;
            // subtitle timing movement is owned by separate drag routes.
            horizontalMultiplier: SubtitleEditModeSegmentPan.fixedHorizontalMultiplier
        )
        context.viewportState.wrappedValue.centerOnFrame(
            targetFrame,
            totalFrames: resolvedTotalFrames,
            viewportWidth: layout.viewportWidth,
            contentWidth: layout.contentWidth
        )

        if finished || editModeSegmentPanLastFrame != targetFrame {
            editModeSegmentPanLastFrame = targetFrame
            callbacks.onFocusViewportCenterFrame(targetFrame, finished)
        }
        if finished {
            PerformanceInteractionIntervalRecorder.shared.end(
                .navigation,
                source: SubtitleEditModeSegmentPan.interactionSource
            )
            editModeSegmentPanAnchor = nil
            editModeSegmentPanLastFrame = nil
        }
    }
}
