import CoreGraphics
import Foundation

nonisolated enum KeyboardNavigationOverlayMode: String, Equatable, Sendable {
    case subtitleEditor = "subtitle_editor"
    case timeline = "timeline"

    init?(forcedEnvironmentValue: String?) {
        guard let forcedEnvironmentValue else { return nil }
        switch forcedEnvironmentValue.lowercased() {
        case "subtitle_editor", "subtitleeditor", "editor":
            self = .subtitleEditor
        case "timeline", "segment":
            self = .timeline
        default:
            return nil
        }
    }

}

nonisolated enum GlobalCanvasScrubGesturePriorityPolicy {
    /// The global canvas is an explicit timeline navigation surface in both
    /// normal and software-keyboard editing modes. Downgrading its zero-distance
    /// drag while editing lets the surrounding timeline gesture win, so taps no
    /// longer move the playhead. Keyboard preservation is owned by the text-input
    /// controller and must not be implemented by weakening this gesture.
    static func prefersHighPriority(
        isTimelineTextEditingOrPreservingKeyboard: Bool
    ) -> Bool {
        true
    }
}

nonisolated enum KeyboardNavigationOverlayVerticalDirection: Sendable {
    case up
    case down
}

nonisolated enum SubtitleTextFocusAdmissionDecision: String, Equatable, Sendable {
    case acceptExistingFocus = "accept_existing_focus"
    case requestEditorModeEntry = "request_editor_mode_entry"
    case rejectDisallowedAcquisition = "reject_disallowed_acquisition"
    case rejectExplicitKeyboardHide = "reject_explicit_keyboard_hide"
}

nonisolated enum KeyboardNavigationOverlayPolicy {
    static let arrowDiameter: CGFloat = 68
    static let centerDiameter: CGFloat = 62
    static let buttonGap: CGFloat = 14
    static let edgePadding: CGFloat = 18
    static let topPadding: CGFloat = 18
    static let bottomPadding: CGFloat = 20
    static let excludedRectPadding: CGFloat = 12
    static let controlTouchSafeExpansion: CGFloat = 10
    static let simulatedKeyboardHeight: CGFloat = 320

    /// Owner (07-18, KEYBOARD_INPUT_SCENES.md): the keyboard-preservation
    /// branches synthesize a 320pt lift so layout holds while iOS momentarily
    /// reports no keyboard. With a hardware keyboard attached there is no
    /// software keyboard to hold space for — the synthetic lift was exactly
    /// what pushed panels around in external scenes, so it stands down.
    static func retainedSoftwareKeyboardHeight(
        current: CGFloat,
        isHardwareKeyboardActive: Bool
    ) -> CGFloat {
        let _ = logKeyboardLifecycleFunction()
        return isHardwareKeyboardActive ? 0 : max(current, simulatedKeyboardHeight)
    }
    static let moveArmLongPressDuration: TimeInterval = 0.3
    static let fixedWidgetVerticalPadding: CGFloat = 20
    static let fixedWidgetMinimumSide: CGFloat = 78
    static let fixedWidgetMaximumSide: CGFloat = 240
    // Keep the floating handle effectively real-time while still filtering
    // sub-pixel noise that can trigger unnecessary state churn.
    static let dragUpdateMinimumDelta: CGFloat = 0.01

    /// Owner (2026-07-29): resuming from the edit-exit retention hold is a
    /// real transfer too. The canonical session is already gone, so
    /// `hasCurrentEditingTarget` is false, but the hidden retention field is
    /// holding the software keyboard up — taking the no-preserve path there
    /// would leave the hold flagged as a post-exit residue after a new session
    /// started. Preserving routes it through the same handoff a row-to-row
    /// transfer uses, which retires the hold and marks the incoming row as
    /// keyboard-preserving.
    static func shouldPreserveKeyboardForTextEditingTransfer(
        hasCurrentEditingTarget: Bool,
        controllerRoutesSpecialNavigationToTextEditing: Bool,
        hasRetainedSoftwareKeyboardFromEditing: Bool = false
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        return hasCurrentEditingTarget
            || controllerRoutesSpecialNavigationToTextEditing
            || hasRetainedSoftwareKeyboardFromEditing
    }

    static func focusedTimelineSubtitleID(
        explicitFocusTargetID: UUID?,
        editingSubtitleID: UUID?,
        suppressesFocusAcquisition: Bool,
        hasPendingExplicitKeyboardHide: Bool,
        hasFocusedTextInputRegistration: Bool
    ) -> UUID? {
        guard !suppressesFocusAcquisition,
              !hasPendingExplicitKeyboardHide,
              !hasFocusedTextInputRegistration else {
            return nil
        }
        return explicitFocusTargetID ?? editingSubtitleID
    }

    static func subtitleTextFocusAdmissionDecision(
        allowsFocusAcquisition: Bool,
        hasPendingExplicitKeyboardHide: Bool,
        isParentFocused: Bool,
        isTextViewFirstResponder: Bool = false
    ) -> SubtitleTextFocusAdmissionDecision {
        let _ = logKeyboardLifecycleFunction()
        if hasPendingExplicitKeyboardHide {
            return .rejectExplicitKeyboardHide
        }
        guard allowsFocusAcquisition else {
            return .rejectDisallowedAcquisition
        }
        // A fast trackpad scrub can publish a transient SwiftUI FocusState=false
        // while the same UIKit text view still owns first responder. Asking the
        // editor to enter editing again in that state tears down the responder
        // surface, emits keyboardWillHide, and can be mistaken for the user's
        // explicit keyboard-hide action. The live responder is authoritative:
        // keep it and let the representable repair the parent focus binding.
        return isParentFocused || isTextViewFirstResponder
            ? .acceptExistingFocus
            : .requestEditorModeEntry
    }

    /// Exactly one UIKit text input may own a subtitle editing session.
    ///
    /// The subtitle-editor list and the timeline both render the active segment,
    /// but only the surface named by `keyboardNavigationMode` may materialize a
    /// `SubtitleMultilineTextInputView`. A second, suppressed text view leaves
    /// another responder candidate alive; row virtualization, playback stop, or
    /// a fast trackpad drag can then make the two views alternately resign and
    /// reacquire the software keyboard.
    ///
    /// Owner 2026-07-29 second pass added a third candidate surface: in
    /// landscape edit mode the edit-mode subtitle overlay is the code-editor
    /// caret host, so the timeline block must stand down there. Passing the
    /// same flag to both gates is what keeps "exactly one text view per
    /// segment" provable — see `editModeOverlayAndTimelineNeverBothRenderTheTextInput`.
    static func shouldRenderTimelineTextInput(
        editingSubtitleID: UUID?,
        segmentID: UUID,
        keyboardNavigationMode: KeyboardNavigationOverlayMode?,
        hostsEditModeSubtitleOverlayEditor: Bool = false
    ) -> Bool {
        editingSubtitleID == segmentID
            && keyboardNavigationMode == .timeline
            && !hostsEditModeSubtitleOverlayEditor
    }

    /// The complement of `shouldRenderTimelineTextInput`: the edit-mode overlay
    /// materializes the text view exactly when the timeline block does not.
    static func shouldRenderEditModeOverlayTextInput(
        editingSubtitleID: UUID?,
        segmentID: UUID,
        keyboardNavigationMode: KeyboardNavigationOverlayMode?,
        hostsEditModeSubtitleOverlayEditor: Bool
    ) -> Bool {
        editingSubtitleID == segmentID
            && keyboardNavigationMode == .timeline
            && hostsEditModeSubtitleOverlayEditor
    }

    /// A stale timeline `FocusState` may survive for one layout transaction
    /// while the pencil switches the editor into the subtitle-editor surface.
    /// The active editing session is authoritative: that stale flag must not
    /// suppress the subtitle-editor row that is trying to become first
    /// responder. Without this precedence the pencil only changes the chrome;
    /// a later timeline drag clears the stale flag and appears to be required
    /// before the software keyboard opens.
    static func shouldSuppressSubtitleEditorRowTextFocus(
        hasActiveTimelineEditingSession: Bool,
        hasActiveSubtitleEditorEditingSession: Bool,
        isTimelineTextFocusFlagSet: Bool,
        isPlaying: Bool,
        hasPlaybackEditingSuspension: Bool
    ) -> Bool {
        hasActiveTimelineEditingSession
            || (isTimelineTextFocusFlagSet && !hasActiveSubtitleEditorEditingSession)
            || isPlaying
            || hasPlaybackEditingSuspension
    }

    static func shouldPreserveTimelineBlurForSameSegmentRefocus(
        selectedSubtitleID: UUID?,
        blurredSegmentID: UUID,
        keyboardHeight: CGFloat,
        keyboardHideBeganWithActiveTextInput: Bool,
        hadRecentTargetKeyboardPreservingTouch: Bool,
        hadAnyRecentKeyboardPreservingTouch: Bool,
        isEditingTimelineSegment: Bool,
        hasPendingExplicitKeyboardHide: Bool = false
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        guard selectedSubtitleID == blurredSegmentID,
              !keyboardHideBeganWithActiveTextInput,
              !hasPendingExplicitKeyboardHide else {
            return false
        }

        if keyboardHeight > 80,
           hadRecentTargetKeyboardPreservingTouch || hadAnyRecentKeyboardPreservingTouch {
            return true
        }

        return isEditingTimelineSegment
    }

    static func shouldUsePortraitIntegratedTouchWidget(
        padLandscapeLayoutIsActive: Bool,
        containerHeight: CGFloat,
        subtitleSegmentsSurfaceWidth: CGFloat,
        keyboardHeight: CGFloat,
        preservesTimelineTextEditing: Bool,
        forcesPortraitIntegratedMode: Bool = forcePortraitIntegratedTouchWidgetForAutomation
    ) -> Bool {
        if forcesPortraitIntegratedMode {
            return keyboardHeight > 80
                && preservesTimelineTextEditing
        }

        return !padLandscapeLayoutIsActive
            && containerHeight > subtitleSegmentsSurfaceWidth
            && keyboardHeight > 80
            && preservesTimelineTextEditing
    }

    private static var forcePortraitIntegratedTouchWidgetForAutomation: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["AISS_FORCE_PORTRAIT_INTEGRATED_TOUCH_WIDGET"] == "1"
        #else
        false
        #endif
    }

    static let overlaySize = CGSize(
        width: arrowDiameter * 2 + centerDiameter + buttonGap * 2,
        height: arrowDiameter * 2 + centerDiameter + buttonGap * 2
    )

    static func usesFixedTouchWidgetNavigation(
        containerSize: CGSize,
        keyboardHeight: CGFloat,
        isTimelineEditing: Bool
    ) -> Bool {
        isTimelineEditing
    }

    static func fixedTouchWidgetSide(availableHeight: CGFloat) -> CGFloat {
        let availableSide = max(1, availableHeight - fixedWidgetVerticalPadding)
        return min(fixedWidgetMaximumSide, max(fixedWidgetMinimumSide, availableSide))
    }

    static func fixedTouchWidgetArrowDiameter(side: CGFloat) -> CGFloat {
        min(58, max(30, side * 0.31))
    }

    static func fixedTouchWidgetCenterDiameter(side: CGFloat) -> CGFloat {
        min(54, max(28, side * 0.28))
    }

    nonisolated enum ControlKind: Equatable, Sendable {
        case up
        case down
        case left
        case right
    }

    nonisolated struct ControlPlacement: Equatable, Sendable {
        let kind: ControlKind
        let center: CGPoint
    }

    nonisolated enum HorizontalAnchor: Equatable, Sendable {
        case left
        case right
    }

    static func fixedHorizontalAnchor(
        in containerSize: CGSize,
        trackpadToolColumnSide: EditorInterfaceSettings.TrackpadToolColumnSide
    ) -> HorizontalAnchor? {
        guard containerSize.height > containerSize.width else {
            return nil
        }
        return trackpadToolColumnSide == .left ? .right : .left
    }

    static func resolvedCenter(
        preferred: CGPoint?,
        in containerSize: CGSize,
        keyboardHeight: CGFloat,
        overlaySize: CGSize = overlaySize,
        fixedHorizontalAnchor: HorizontalAnchor? = nil,
        avoiding excludedRect: CGRect? = nil
    ) -> CGPoint {
        let baseCenter = fixedHorizontalAnchor.map {
            defaultCenter(
                in: containerSize,
                keyboardHeight: keyboardHeight,
                overlaySize: overlaySize,
                horizontalAnchor: $0
            )
        } ?? preferred ?? defaultCenter(
            in: containerSize,
            keyboardHeight: keyboardHeight,
            overlaySize: overlaySize
        )
        return clampedCenter(
            baseCenter,
            in: containerSize,
            keyboardHeight: keyboardHeight,
            overlaySize: overlaySize,
            avoiding: excludedRect
        )
    }

    static func defaultCenter(
        in containerSize: CGSize,
        keyboardHeight: CGFloat,
        overlaySize: CGSize = overlaySize,
        horizontalAnchor: HorizontalAnchor = .right
    ) -> CGPoint {
        let centerX: CGFloat
        switch horizontalAnchor {
        case .left:
            centerX = overlaySize.width / 2 + edgePadding
        case .right:
            centerX = containerSize.width - overlaySize.width / 2 - edgePadding
        }
        return clampedCenter(
            CGPoint(
                x: centerX,
                y: containerSize.height - keyboardHeight - overlaySize.height / 2 - bottomPadding
            ),
            in: containerSize,
            keyboardHeight: keyboardHeight,
            overlaySize: overlaySize
        )
    }

    static func clampedCenter(
        _ center: CGPoint,
        in containerSize: CGSize,
        keyboardHeight: CGFloat,
        overlaySize: CGSize = overlaySize,
        avoiding excludedRect: CGRect? = nil
    ) -> CGPoint {
        let keyboardInset = max(0, keyboardHeight)
        let halfWidth = overlaySize.width / 2
        let halfHeight = overlaySize.height / 2
        let minX = halfWidth + edgePadding
        let maxX = max(minX, containerSize.width - halfWidth - edgePadding)
        let minY = halfHeight + topPadding
        // Keep the draggable hub above the software keyboard, but don't pin the
        // entire diamond that high or the handle feels artificially stuck.
        let keyboardDragHandleHalfHeight = keyboardInset > 0
            ? centerDiameter / 2
            : halfHeight
        let maxY = max(
            minY,
            containerSize.height - keyboardInset - keyboardDragHandleHalfHeight - bottomPadding
        )
        let baseCenter = CGPoint(
            x: min(max(center.x, minX), maxX),
            y: min(max(center.y, minY), maxY)
        )
        guard let excludedRect else {
            return baseCenter
        }
        return avoidedCenter(
            from: baseCenter,
            excludedRect: excludedRect,
            in: containerSize,
            keyboardHeight: keyboardHeight,
            overlaySize: overlaySize
        )
    }

    static func nextClampedCenter(
        origin: CGPoint,
        translation: CGSize,
        in containerSize: CGSize,
        keyboardHeight: CGFloat,
        overlaySize: CGSize = overlaySize,
        minimumDelta: CGFloat = dragUpdateMinimumDelta,
        avoiding excludedRect: CGRect? = nil
    ) -> CGPoint? {
        let target = clampedCenter(
            CGPoint(
                x: origin.x + translation.width,
                y: origin.y + translation.height
            ),
            in: containerSize,
            keyboardHeight: keyboardHeight,
            overlaySize: overlaySize,
            avoiding: excludedRect
        )
        guard abs(target.x - origin.x) >= minimumDelta || abs(target.y - origin.y) >= minimumDelta else {
            return nil
        }
        return target
    }

    static func isMoveDragArmed(pressDuration: TimeInterval) -> Bool {
        pressDuration >= moveArmLongPressDuration
    }

    private static func avoidedCenter(
        from center: CGPoint,
        excludedRect: CGRect,
        in containerSize: CGSize,
        keyboardHeight: CGFloat,
        overlaySize: CGSize
    ) -> CGPoint {
        let expandedExcludedRect = excludedRect.insetBy(
            dx: -excludedRectPadding,
            dy: -excludedRectPadding
        )
        guard overlayRect(for: center, overlaySize: overlaySize).intersects(expandedExcludedRect) else {
            return center
        }

        let candidateCenters = [
            CGPoint(
                x: center.x,
                y: expandedExcludedRect.minY - overlaySize.height / 2 - bottomPadding
            ),
            CGPoint(
                x: expandedExcludedRect.minX - overlaySize.width / 2 - edgePadding,
                y: center.y
            ),
            CGPoint(
                x: expandedExcludedRect.maxX + overlaySize.width / 2 + edgePadding,
                y: center.y
            ),
            CGPoint(
                x: center.x,
                y: expandedExcludedRect.maxY + overlaySize.height / 2 + topPadding
            )
        ]

        let safeCandidates = candidateCenters.compactMap { candidate -> CGPoint? in
            let clampedCandidate = clampedCenter(
                candidate,
                in: containerSize,
                keyboardHeight: keyboardHeight,
                overlaySize: overlaySize,
                avoiding: nil
            )
            let candidateRect = overlayRect(for: clampedCandidate, overlaySize: overlaySize)
            guard !candidateRect.intersects(expandedExcludedRect) else {
                return nil
            }
            return clampedCandidate
        }

        guard let resolvedCandidate = safeCandidates.min(by: {
            hypot($0.x - center.x, $0.y - center.y) < hypot($1.x - center.x, $1.y - center.y)
        }) else {
            return center
        }
        return resolvedCandidate
    }

    private static func overlayRect(
        for center: CGPoint,
        overlaySize: CGSize
    ) -> CGRect {
        CGRect(
            x: center.x - overlaySize.width / 2,
            y: center.y - overlaySize.height / 2,
            width: overlaySize.width,
            height: overlaySize.height
        )
    }

    static func controlPlacements(
        for mode: KeyboardNavigationOverlayMode,
        overlaySize: CGSize = overlaySize
    ) -> [ControlPlacement] {
        let horizontalY = overlaySize.height / 2
        let topY = arrowDiameter / 2
        let bottomY = overlaySize.height - arrowDiameter / 2

        // Both overlay modes lay the four arrows out identically. The switch
        // stays exhaustive so a future third mode must state its own placement
        // instead of silently inheriting this ring.
        switch mode {
        case .subtitleEditor, .timeline:
            return [
                ControlPlacement(kind: .up, center: CGPoint(x: overlaySize.width / 2, y: topY)),
                ControlPlacement(kind: .down, center: CGPoint(x: overlaySize.width / 2, y: bottomY)),
                ControlPlacement(kind: .left, center: CGPoint(x: arrowDiameter / 2, y: horizontalY)),
                ControlPlacement(kind: .right, center: CGPoint(x: overlaySize.width - arrowDiameter / 2, y: horizontalY))
            ]
        }
    }

    static func touchSafeRects(
        for mode: KeyboardNavigationOverlayMode,
        center: CGPoint,
        overlaySize: CGSize = overlaySize
    ) -> [CGRect] {
        let overlayOrigin = CGPoint(
            x: center.x - overlaySize.width / 2,
            y: center.y - overlaySize.height / 2
        )
        let controlRects = controlPlacements(for: mode, overlaySize: overlaySize).map { placement in
            CGRect(
                x: overlayOrigin.x + placement.center.x - arrowDiameter / 2,
                y: overlayOrigin.y + placement.center.y - arrowDiameter / 2,
                width: arrowDiameter,
                height: arrowDiameter
            ).insetBy(dx: -controlTouchSafeExpansion, dy: -controlTouchSafeExpansion)
        }
        let centerRect = CGRect(
            x: overlayOrigin.x + overlaySize.width / 2 - centerDiameter / 2,
            y: overlayOrigin.y + overlaySize.height / 2 - centerDiameter / 2,
            width: centerDiameter,
            height: centerDiameter
        ).insetBy(dx: -controlTouchSafeExpansion, dy: -controlTouchSafeExpansion)
        return controlRects + [centerRect]
    }

    static func adjacentEditableSubtitleID(
        in subtitles: [SubtitleSegment],
        currentID: UUID,
        direction: KeyboardNavigationOverlayVerticalDirection
    ) -> UUID? {
        guard let currentIndex = subtitles.firstIndex(where: { $0.id == currentID }) else {
            return nil
        }
        switch direction {
        case .up:
            let targetIndex = subtitles.index(before: currentIndex)
            return subtitles.indices.contains(targetIndex) ? subtitles[targetIndex].id : nil
        case .down:
            let targetIndex = subtitles.index(after: currentIndex)
            return subtitles.indices.contains(targetIndex) ? subtitles[targetIndex].id : nil
        }
    }

    static func resolvedFocusContext(
        forcedMode: KeyboardNavigationOverlayMode?,
        activeRegisteredMode: KeyboardNavigationOverlayMode?,
        forceKeyboardLayout: Bool,
        isSubtitleEditorTextFocused: Bool,
        editingSubtitleEditorID: UUID?,
        isTimelineSubtitleTextFocused: Bool,
        editingTimelineSubtitleID: UUID?,
        keyboardHeight: CGFloat
    ) -> EditorKeyboardFocusContext {
        if let forcedMode {
            switch forcedMode {
            case .subtitleEditor:
                return .subtitleEditor
            case .timeline:
                return .timeline
            }
        }

        if let activeRegisteredMode {
            switch activeRegisteredMode {
            case .subtitleEditor:
                return .subtitleEditor
            case .timeline:
                return .timeline
            }
        }

        if forceKeyboardLayout {
            return .timeline
        }

        if isSubtitleEditorTextFocused || editingSubtitleEditorID != nil {
            return .subtitleEditor
        }

        if isTimelineSubtitleTextFocused || editingTimelineSubtitleID != nil {
            return .timeline
        }

        guard keyboardHeight > 80 else {
            return .none
        }

        return .none
    }

    static func shouldIgnoreKeyboardSafeAreaDuringTextEditing(
        isSubtitleEditorTextFocused: Bool,
        editingSubtitleEditorID: UUID?,
        isTimelineSubtitleTextFocused: Bool,
        editingTimelineSubtitleID: UUID?
    ) -> Bool {
        isSubtitleEditorTextFocused
            || editingSubtitleEditorID != nil
            || isTimelineSubtitleTextFocused
            || editingTimelineSubtitleID != nil
    }

    static func shouldUsePhoneOutsideKeyboardEditDismissOverlay(
        baseMode: EditorWidgetLayoutMode,
        keyboardHeight: CGFloat,
        isSubtitleEditorTextFocused: Bool,
        isTimelineSubtitleTextFocused: Bool,
        editingSubtitleEditorID: UUID?,
        editingTimelineSubtitleID: UUID?
    ) -> Bool {
        guard baseMode == .phonePortrait,
              keyboardHeight > 80 else {
            return false
        }
        return shouldIgnoreKeyboardSafeAreaDuringTextEditing(
            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
            editingSubtitleEditorID: editingSubtitleEditorID,
            isTimelineSubtitleTextFocused: isTimelineSubtitleTextFocused,
            editingTimelineSubtitleID: editingTimelineSubtitleID
        )
    }

    static func phoneOutsideKeyboardEditDismissFrame(
        containerSize: CGSize,
        keyboardHeight: CGFloat
    ) -> CGRect? {
        guard containerSize.width > 0,
              containerSize.height > 0,
              keyboardHeight > 80 else {
            return nil
        }
        let keyboardTopY = min(
            containerSize.height,
            max(0, containerSize.height - max(0, keyboardHeight))
        )
        guard keyboardTopY > 0 else {
            return nil
        }
        return CGRect(
            x: 0,
            y: 0,
            width: containerSize.width,
            height: keyboardTopY
        )
    }

    static func subtitleSegmentsKeyboardLiftInset(
        keyboardHeight: CGFloat,
        isSubtitleEditorTextFocused: Bool,
        editingSubtitleEditorID: UUID?,
        isTimelineSubtitleTextFocused: Bool,
        editingTimelineSubtitleID: UUID?
    ) -> CGFloat {
        let _ = isSubtitleEditorTextFocused
        let _ = editingSubtitleEditorID
        guard keyboardHeight > 80,
              isTimelineSubtitleTextFocused || editingTimelineSubtitleID != nil else {
            return 0
        }
        return keyboardHeight
    }

    static func subtitleSegmentsKeyboardLiftedFrame(
        _ frame: CGRect,
        topReservedHeight: CGFloat,
        containerHeight: CGFloat,
        keyboardHeight: CGFloat,
        focusedVisibleHeight: CGFloat? = nil,
        isSubtitleEditorTextFocused: Bool,
        editingSubtitleEditorID: UUID?,
        isTimelineSubtitleTextFocused: Bool,
        editingTimelineSubtitleID: UUID?
    ) -> CGRect {
        let lift = subtitleSegmentsKeyboardLiftInset(
            keyboardHeight: keyboardHeight,
            isSubtitleEditorTextFocused: isSubtitleEditorTextFocused,
            editingSubtitleEditorID: editingSubtitleEditorID,
            isTimelineSubtitleTextFocused: isTimelineSubtitleTextFocused,
            editingTimelineSubtitleID: editingTimelineSubtitleID
        )
        guard lift > 0 else { return frame }
        var lifted = frame
        // Contract: timeline subtitle-segment editing keeps the subtitle track
        // plus the attached global canvas visible above the iPad keyboard.
        let keyboardTopY = max(topReservedHeight, containerHeight - lift)
        let focusedHeight = max(1, min(frame.height, focusedVisibleHeight ?? frame.height))
        lifted.origin.y = max(topReservedHeight, keyboardTopY - focusedHeight)
        lifted.size.height = focusedHeight
        return lifted
    }

    static func subtitleEditorKeyboardClampedFrame(
        _ frame: CGRect,
        topReservedHeight: CGFloat,
        containerHeight: CGFloat,
        keyboardHeight: CGFloat,
        keyboardClearance: CGFloat = 8
    ) -> CGRect {
        guard keyboardHeight > 80 else { return frame }
        let keyboardTopY = max(topReservedHeight, containerHeight - keyboardHeight)
        let visibleBottomY = keyboardTopY - keyboardClearance
        guard frame.maxY > visibleBottomY else {
            return frame
        }
        var clamped = frame
        clamped.size.height = max(1, visibleBottomY - frame.minY)
        return clamped
    }

    static func shouldDismissEditingOnSoftwareKeyboardHide(
        keyboardHeight: CGFloat,
        isHardwareKeyboardActive: Bool = false,
        isFloatingNavigationInteractionActive: Bool,
        isKeyboardRetentionActive: Bool,
        isKeyboardPersistenceLocked: Bool,
        hasPendingSubtitleEditorTransfer: Bool,
        isBlockingFocusAcquisitionForKeyboardHide: Bool,
        hasRecentKeyboardPreservingTouch: Bool = false,
        hasPendingExplicitKeyboardHide: Bool = false,
        isSubtitleEditorTextFocused: Bool,
        isTimelineSubtitleTextFocused: Bool,
        editingSubtitleEditorID: UUID?,
        editingTimelineSubtitleID: UUID?
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        if isKeyboardPersistenceLocked {
            return false
        }
        if isSubtitleEditorTextFocused || isTimelineSubtitleTextFocused {
            return false
        }
        if hasPendingExplicitKeyboardHide {
            return editingSubtitleEditorID != nil || editingTimelineSubtitleID != nil
        }
        if isHardwareKeyboardActive,
           keyboardHeight <= 80,
           editingSubtitleEditorID != nil || editingTimelineSubtitleID != nil {
            return false
        }
        let isNavigationFocusAcquisition = shouldPreserveKeyboardHideForNavigationFocus(
            isKeyboardRetentionActive: isKeyboardRetentionActive,
            isBlockingFocusAcquisitionForKeyboardHide: isBlockingFocusAcquisitionForKeyboardHide,
            hasRecentKeyboardPreservingTouch: hasRecentKeyboardPreservingTouch
        )
        if isNavigationFocusAcquisition {
            return false
        }
        return (editingSubtitleEditorID != nil || editingTimelineSubtitleID != nil)
            // Floating arrow/control taps are the only allowed software-hide
            // suppression path. Do not broaden this back to stale retention,
            // or the iPad keyboard hide key will refocus the editor.
            && !isFloatingNavigationInteractionActive
            && !hasPendingSubtitleEditorTransfer
    }

    /// Owner absolute rule: a genuine user-initiated software-keyboard hide (the
    /// iPad keyboard dismiss key or equivalent) — as opposed to a transient
    /// will-hide emitted while first responder is being handed between rows.
    /// When this is true the editing session MUST end and no shield may re-raise
    /// the keyboard.
    ///
    /// It deliberately does NOT require a currently-focused text input (that
    /// omission is what makes a settled edit inside the retention-release window
    /// still dismiss) and does NOT treat `isKeyboardRetentionActive` alone as a
    /// blocker. The blocker set is exactly the "keyboard must survive"
    /// navigation signals, so row-to-row navigation and boundary drag — all of
    /// which set one of these flags synchronously before their transient hide —
    /// fall through to the normal preservation ladder untouched.
    static func isUserInitiatedKeyboardHide(
        hasEditingSession: Bool,
        keyboardWasVisibleDuringTextEditingSession: Bool,
        activeTextViewIsFirstResponder: Bool,
        keyboardRetentionTextFieldIsFirstResponder: Bool = false,
        isHardwareKeyboardActive: Bool,
        isFloatingNavigationInteractionActive: Bool,
        hasPendingSubtitleEditorTransfer: Bool,
        isBlockingFocusAcquisitionForKeyboardHide: Bool,
        isBoundaryDragKeyboardPreservationActive: Bool,
        hasRecentBoundaryJumpPreservation: Bool,
        hasRecentKeyboardPreservingTouch: Bool,
        hasPendingKeyboardRetentionInput: Bool,
        hasRecentSubtitleListScrollRetention: Bool
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        return hasEditingSession
            && keyboardWasVisibleDuringTextEditingSession
            // Current iPad evidence distinguishes the keyboard's explicit hide
            // key from a SwiftUI/UIKit surface rebuild: genuine hides arrive
            // while the visible text view is still first responder. A rebuild
            // tears the text view down first and then emits willHide with no
            // registered responder. Treating that detached notification as a
            // user action exits editing and makes the next pencil tap re-enter.
            //
            // A settled edit can intentionally park first responder ownership
            // on the retention field while the visible row is virtualized. The
            // iPad hide key then arrives with that field still owning the
            // keyboard. Treat it as the same genuine user action; navigation,
            // drag and scroll churn remains protected by the blockers below.
            && (
                activeTextViewIsFirstResponder
                || keyboardRetentionTextFieldIsFirstResponder
            )
            && !isHardwareKeyboardActive
            && !isFloatingNavigationInteractionActive
            && !hasPendingSubtitleEditorTransfer
            && !isBlockingFocusAcquisitionForKeyboardHide
            && !isBoundaryDragKeyboardPreservationActive
            && !hasRecentBoundaryJumpPreservation
            && !hasRecentKeyboardPreservingTouch
            && !hasPendingKeyboardRetentionInput
            // Owner (07-18, v353 device log): a manual subtitle-list scroll that
            // virtualized the focused row emits a transient will-hide with no
            // focused text view. That is not a user hide — retention keeps the
            // keyboard and edit mode stays active (contract item 7).
            && !hasRecentSubtitleListScrollRetention
    }

    /// The only safe point to prevent UIKit's keyboard animation during a
    /// SwiftUI row replacement is before the focused UIView is dismantled.
    /// Terminal hide has already armed the explicit-hide latch, so it is
    /// excluded and continues to tear the responder chain down normally.
    /// Hardware-keyboard editing suppresses the software keyboard, so it must
    /// return directly to the global shortcut responder without this field.
    static func shouldPrepareKeyboardRetentionBeforeTextInputDismantle(
        isTextViewFirstResponder: Bool,
        isParentFocused: Bool,
        allowsFocusAcquisition: Bool,
        hasPendingExplicitKeyboardHide: Bool,
        suppressesSoftwareKeyboard: Bool
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        return isTextViewFirstResponder
            && isParentFocused
            && allowsFocusAcquisition
            && !hasPendingExplicitKeyboardHide
            && !suppressesSoftwareKeyboard
    }

    /// When there are no document-backed subtitle rows, the editor may still
    /// expose a synthetic full-duration gap in `editorSubtitles`. That gap has
    /// no timeline text view to acquire focus, so retention must not re-open a
    /// software keyboard that the user explicitly hid.
    static func shouldDismissEmptyTimelineEditingOnKeyboardHide(
        timelineSubtitleCount: Int,
        editingSubtitleEditorID: UUID?,
        editingTimelineSubtitleID: UUID?
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        return timelineSubtitleCount == 0
            && (editingSubtitleEditorID != nil || editingTimelineSubtitleID != nil)
    }

    /// Sibling of `shouldDismissEmptyTimelineEditingOnKeyboardHide` for the
    /// NON-empty timeline.
    ///
    /// A gap row's input surface is the hidden keyboard-retention field, not a
    /// `SubtitleMultilineUITextView` — that is intentional and must stay. But it
    /// means `keyboardRetentionInputSegmentID` is armed for the whole gap edit,
    /// and `isUserInitiatedKeyboardHide` reads that as
    /// `hasPendingKeyboardRetentionInput` — a "keyboard must survive" signal — so
    /// the user's hide is refused and nothing on the hide path can clear it. The
    /// empty-timeline hatch above rescues that only when the document has no
    /// rows; a gap in a populated timeline had no hatch at all.
    ///
    /// Armed retention on a gap is not a transfer in flight: no text view is
    /// coming to take focus, so no arrival will ever release it. Once the gap's
    /// retention is armed for the very segment being edited and nothing else is
    /// in flight, a hide is a genuine user hide.
    ///
    /// This does NOT disarm retention — it ends the editing session, the same
    /// statement the empty-timeline sibling makes. Typing into a gap posts no
    /// hide notification and never reaches here.
    ///
    /// Two IDENTITY checks are what make this a hatch and not a hole. Both ask
    /// the same question: is this state an incoming transfer, or is it the gap's
    /// own stranded bookkeeping?
    ///
    /// 1. `keyboardRetentionInputSegmentID == editingSegmentID` — retention armed
    ///    for a DIFFERENT segment is a real transfer in flight and still blocks.
    /// 2. `focusAcquisitionShieldSegmentID` is nil or the gap ITSELF. Entering a
    ///    gap from another row runs `prepareSubtitleEditorTransfer`, which arms
    ///    the focus shield FOR the gap — and the shield's only release is
    ///    `completeSubtitleEditorTransferIfNeeded` on focus arrival, which for a
    ///    gap never comes. So `isBlockingFocusAcquisitionForKeyboardHide` is
    ///    permanently true for the whole gap edit; gating on it would make this
    ///    hatch dead code. A shield on the gap being edited is stranded, not an
    ///    acquisition; a shield on a DIFFERENT segment is a live acquisition and
    ///    still blocks.
    static func shouldDismissGapEditingOnKeyboardHide(
        isEditingGapSegment: Bool,
        keyboardRetentionInputSegmentID: UUID?,
        editingSubtitleEditorID: UUID?,
        editingTimelineSubtitleID: UUID?,
        focusAcquisitionShieldSegmentID: UUID?,
        hasPendingSubtitleEditorTransfer: Bool,
        isFloatingNavigationInteractionActive: Bool,
        isBoundaryDragKeyboardPreservationActive: Bool,
        isKeyboardPersistenceLocked: Bool
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        guard isEditingGapSegment,
              let editingSegmentID = editingTimelineSubtitleID ?? editingSubtitleEditorID,
              keyboardRetentionInputSegmentID == editingSegmentID,
              focusAcquisitionShieldSegmentID == nil
                || focusAcquisitionShieldSegmentID == editingSegmentID else {
            return false
        }
        return !isKeyboardPersistenceLocked
            && !hasPendingSubtitleEditorTransfer
            && !isFloatingNavigationInteractionActive
            && !isBoundaryDragKeyboardPreservationActive
    }

    static func shouldPreserveKeyboardHideForNavigationFocus(
        isKeyboardRetentionActive: Bool,
        isBlockingFocusAcquisitionForKeyboardHide: Bool,
        hasRecentKeyboardPreservingTouch: Bool
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        guard isBlockingFocusAcquisitionForKeyboardHide else {
            return false
        }
        return true
    }

    static func shouldUseLandscapeNormalAfterKeyboardDismissal(
        baseMode: EditorWidgetLayoutMode,
        hasEditingSession: Bool,
        routesTextNavigation: Bool,
        hasActiveTextInputRegistration: Bool,
        hasPendingExplicitKeyboardHide: Bool,
        isKeyboardRetentionActive: Bool,
        isSubtitleEditorTextFocused: Bool,
        isTimelineSubtitleTextFocused: Bool,
        keyboardHeight: CGFloat
    ) -> Bool {
        guard baseMode == .padLandscape else {
            return false
        }
        guard hasEditingSession else {
            return false
        }
        guard keyboardHeight <= 80 else {
            return false
        }
        if hasPendingExplicitKeyboardHide {
            return !isKeyboardRetentionActive
        }
        return !routesTextNavigation
            && !hasActiveTextInputRegistration
            && !isKeyboardRetentionActive
            && !isSubtitleEditorTextFocused
            && !isTimelineSubtitleTextFocused
    }

    /// A delayed will-hide can arrive after an editing exit has already removed
    /// both the canonical session and its UITextView registration. There is no
    /// valid destination to preserve in that state, so any residual retention
    /// must be finalized instead of reporting a preserved keyboard hide.
    static func shouldFinalizeKeyboardHideWithoutEditingTarget(
        hasEditingSession: Bool,
        activeTextInputSegmentID: UUID?
    ) -> Bool {
        !hasEditingSession && activeTextInputSegmentID == nil
    }

    static func shouldFinalizeEditingOnSoftwareKeyboardDidHide(
        isHardwareKeyboardActive: Bool = false,
        isKeyboardRetentionActive _: Bool,
        isKeyboardPersistenceLocked _: Bool,
        hasPendingSubtitleEditorTransfer _: Bool,
        isBlockingFocusAcquisitionForKeyboardHide _: Bool,
        hasPendingExplicitKeyboardHide: Bool = false,
        hasActiveTextInputRegistration _: Bool,
        keyboardHideBeganWithActiveTextInput _: Bool,
        keyboardWasVisibleDuringTextEditingSession _: Bool = false,
        hasEditingSession: Bool = false,
        editingSubtitleEditorID: UUID?,
        editingTimelineSubtitleID: UUID?
    ) -> Bool {
        let _ = logKeyboardLifecycleFunction()
        // Owner absolute contract (2026-08-01): a completed software-keyboard
        // hide is itself the terminal edit-mode signal. Responder registration,
        // retention, focus-transfer and persistence flags are stale bookkeeping
        // once UIKit has confirmed `keyboardDidHide`; none may keep edit mode
        // alive. A hardware-keyboard connection is the sole non-terminal hide
        // notification unless the user explicitly requested the hide.
        return (!isHardwareKeyboardActive || hasPendingExplicitKeyboardHide)
            && (
                hasEditingSession
                || editingSubtitleEditorID != nil
                || editingTimelineSubtitleID != nil
            )
    }
}
