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
        cancelDeferredSubtitleEditTextFocus()
        subtitleEditTextFocusTargetID = isGap ? nil : segmentID
    }

    func cancelDeferredSubtitleEditTextFocus() {
        pendingSubtitleEditTextFocusTask?.cancel()
        pendingSubtitleEditTextFocusTask = nil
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
        timelineSelectionFollowBehavior = .keepVisible(edgeInset: 120)
        timelineSelectionFocusToken = "subtitle-edit-vertical-nav:\(targetID.uuidString):\(UUID().uuidString)"
        pendingSubtitleSplitDraft = nil
        pendingSilencePlayheadAddDraft = nil
        pendingSubtitleMergeProposal = nil
        pendingSubtitleSelectionAction = nil
        activeSubtitleSelectionMove = nil
        return true
    }

    private var subtitleEditModeNavigationSubtitles: [SubtitleSegment] {
        timelineSubtitles.isEmpty ? editorSubtitles : timelineSubtitles
    }

    private func requestImmediateSubtitleEditTextFocus(to segmentID: UUID) {
        textInputNavigationController.prepareFastNavigationFocusAcquisition(to: segmentID)
        subtitleEditTextFocusTargetID = segmentID
        scheduleDeferredSubtitleEditTextFocus(to: segmentID)
    }

    private func scheduleDeferredSubtitleEditTextFocus(to segmentID: UUID) {
        pendingSubtitleEditTextFocusTask?.cancel()
        pendingSubtitleEditTextFocusTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: SubtitleEditModeCoordinator.deferredFocusDelayNanoseconds)
            guard !Task.isCancelled,
                  editingTimelineSubtitleID == segmentID else {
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
                  editingTimelineSubtitleID == segmentID else {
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
        layout: TimelineViewportLayout,
        totalFrames: Int
    ) {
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
            horizontalMultiplier: editorInterfaceSettings.trackpadHorizontalSensitivityMultiplier
        )
        let targetContentX = layout.contentWidth
            * CGFloat(targetFrame)
            / CGFloat(resolvedTotalFrames)
        context.viewportState.wrappedValue.revealContentRange(
            viewportWidth: layout.viewportWidth,
            contentWidth: layout.contentWidth,
            startContentX: targetContentX,
            endContentX: targetContentX,
            edgeInset: 120
        )

        if finished || editModeSegmentPanLastFrame != targetFrame {
            editModeSegmentPanLastFrame = targetFrame
            callbacks.onFocusViewportCenterFrame(targetFrame, finished)
        }
        if finished {
            editModeSegmentPanAnchor = nil
            editModeSegmentPanLastFrame = nil
        }
    }
}
