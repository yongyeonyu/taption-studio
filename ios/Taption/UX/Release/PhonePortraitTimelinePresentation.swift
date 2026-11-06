import CoreGraphics
import UIKit

nonisolated enum PhoneTransportButtonFlowLayoutPolicy {
    struct Arrangement {
        let size: CGSize
        let frames: [CGRect]
    }

    static func arrange(
        buttonCount: Int,
        buttonSize: CGSize,
        spacing: CGFloat,
        availableWidth: CGFloat? = nil
    ) -> Arrangement {
        guard buttonCount > 0 else { return Arrangement(size: .zero, frames: []) }
        let intrinsicWidth = CGFloat(buttonCount) * buttonSize.width
            + CGFloat(buttonCount - 1) * spacing
        let width = min(intrinsicWidth, max(buttonSize.width, availableWidth ?? intrinsicWidth))
        // Subpoint rounding at an exact fit must not create an extra row.
        let capacity = max(1, min(buttonCount,
            Int((width + spacing + 0.000_001) / (buttonSize.width + spacing))))
        let rows = (buttonCount + capacity - 1) / capacity
        // Balance the last row without changing the left-to-right action order.
        let columns = (buttonCount + rows - 1) / rows
        let frames = (0..<buttonCount).map { index in
            let row = index / columns
            let count = min(columns, buttonCount - row * columns)
            let rowWidth = CGFloat(count) * buttonSize.width + CGFloat(count - 1) * spacing
            return CGRect(
                x: (width - rowWidth) / 2 + CGFloat(index % columns) * (buttonSize.width + spacing),
                y: CGFloat(row) * (buttonSize.height + spacing),
                width: buttonSize.width, height: buttonSize.height
            )
        }
        return Arrangement(
            size: CGSize(width: width, height: CGFloat(rows) * buttonSize.height
                + CGFloat(rows - 1) * spacing),
            frames: frames
        )
    }
}

/// Phase 2 of the iPhone portrait restructure (owner batch 2026-08-04 #10,
/// approved "승인"): navigation and tool actions fold into ONE floating
/// transport pill anchored directly above the timeline stack (waveform lane +
/// subtitle track + global canvas), and the zoom controls leave the trackpad
/// control column for a compact inline strip under the timeline.
///
/// The two user-repositionable trackpad lanes remain an iPad contract:
/// `transportLiftAdjustment` (EditorCanvasView+WidgetLayout) is untouched and
/// keeps returning 0 for the bottom lane, because `PhoneBottomMenuBarView`
/// infers `usesTopPlaybackLane` from exactly that zero. The phone branch
/// happens at the bottom-menu call site instead, through this policy.
nonisolated enum PhoneTransportPillPlacement {
    /// Visible gap between the pill's bottom edge and the top of the waveform
    /// lane (the topmost timeline lane).
    static let gapAboveTimeline: CGFloat = 6
    /// Gap between the pill's bottom edge and the top of the touch widget.
    static let gapAboveTrackpad: CGFloat = 6
    /// Top safe-area inset of the key window (status bar / Dynamic Island), 0
    /// when no window is attached (tests).
    @MainActor
    static var statusBarInset: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.windows.first }
            .first?.safeAreaInsets.top ?? 0
    }

    /// Bottom safe-area inset of the key window (home indicator), 0 when no
    /// window is attached (tests).
    @MainActor
    static var homeIndicatorInset: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.windows.first }
            .first?.safeAreaInsets.bottom ?? 0
    }
    /// `FooterVideoTransportControlsView` pads its pill chrome by 5pt on every
    /// side after the background is applied, so the lift has to clear that
    /// outer padding for the VISIBLE pill bottom to land on the anchor.
    static let transportChromeOuterPadding: CGFloat = 5
    /// The transport chrome's internal vertical padding around the button row.
    static let transportChromeVerticalPadding: CGFloat = 5
    /// Compact (phone-width) transport button size — one source of truth
    /// shared with `PhoneBottomMenuBarView`.
    static let compactTransportButtonSize: CGFloat = 58 * 0.62
    /// Compact transport button spacing shared with `PhoneBottomMenuBarView`.
    static let compactTransportButtonSpacing: CGFloat = 5 * 0.7
    static let compactBarHorizontalInset: CGFloat = 14
    struct CompactGeometry {
        let barInset: CGFloat
        let buttonSpacing: CGFloat
        let innerPadding: CGFloat
        let outerPadding: CGFloat
        var buttonCount: Int = PlaybackShuttleGuideLayoutPolicy.transportButtonCount

        var intrinsicWidth: CGFloat {
            CGFloat(buttonCount) * compactTransportButtonSize
                + CGFloat(max(0, buttonCount - 1)) * buttonSpacing
                + (innerPadding + outerPadding) * 2
        }
    }

    static func compactGeometry(
        containerWidth: CGFloat,
        buttonCount: Int = PlaybackShuttleGuideLayoutPolicy.transportButtonCount
    ) -> CompactGeometry {
        let full = CompactGeometry(barInset: compactBarHorizontalInset,
                                   buttonSpacing: compactTransportButtonSpacing,
                                   innerPadding: PlaybackShuttleGuideLayoutPolicy.transportHorizontalPadding,
                                   outerPadding: transportChromeOuterPadding,
                                   buttonCount: buttonCount)
        guard full.intrinsicWidth + full.barInset * 2 > containerWidth else { return full }
        let rowWidth = max(0, containerWidth - 8)
        let buttonsWidth = CGFloat(buttonCount) * compactTransportButtonSize
        return CompactGeometry(barInset: 4,
                               buttonSpacing: min(compactTransportButtonSpacing,
                                                  max(0, (rowWidth - buttonsWidth) / CGFloat(max(1, buttonCount - 1)))),
                               innerPadding: 0, outerPadding: 0,
                               buttonCount: buttonCount)
    }
    /// `PhoneBottomMenuBarView` insets its content by this from the bar's
    /// bottom edge before any lift applies (compact and expanded share it).
    static let barBottomContentInset: CGFloat = 4 + 12

    /// The bar stays at the screen bottom behind the keyboard, so the pill's
    /// lift is measured from the keyboard's top edge, not from the bar.
    static let keyboardEdgeGap: CGFloat = 6

    static func keyboardEdgeLift(
        bottomMenuFrame: CGRect,
        containerHeight: CGFloat,
        keyboardHeight: CGFloat
    ) -> CGFloat {
        let restingBottom = bottomMenuFrame.maxY - barBottomContentInset
        let keyboardTop = containerHeight - keyboardHeight
        return max(0, restingBottom - (keyboardTop - keyboardEdgeGap))
    }

    /// The transport locks to the keyboard edge while a subtitle is edited with
    /// the keyboard up. iPhone's pencil edits in the subtitle panel, so the
    /// phone also counts that edit (PHNCHR1105).
    static func locksToKeyboardEdge(
        keyboardHeight: CGFloat,
        isEditingTimelineSubtitle: Bool,
        isEditingSubtitleEditor: Bool,
        isPhoneIdiom: Bool
    ) -> Bool {
        keyboardHeight > 80
            && (isEditingTimelineSubtitle || (isPhoneIdiom && isEditingSubtitleEditor))
    }

    /// The keyboard-edge lift belongs to the anchored portrait pill only;
    /// phone landscape keeps its lane placement (PHNCHR1105 review).
    static func usesKeyboardEdgeLift(
        locksToKeyboardEdge: Bool,
        isPhoneIdiom: Bool,
        editorUIMode: EditorUIMode?
    ) -> Bool {
        locksToKeyboardEdge && isActive(isPhoneIdiom: isPhoneIdiom, editorUIMode: editorUIMode)
    }

    /// Height of the visible pill chrome (buttons + internal padding).
    static var compactVisiblePillHeight: CGFloat {
        compactTransportButtonSize + transportChromeVerticalPadding * 2
    }

    /// Phase 2 applies on the iPhone idiom outside the landscape layouts.
    /// Phone portrait resolves `EditorUIMode == nil` (phonePortrait and
    /// keyboardFocused base modes both return nil), so anything that is not
    /// explicitly a landscape mode is the restructured portrait surface.
    static func isActive(isPhoneIdiom: Bool, editorUIMode: EditorUIMode?) -> Bool {
        isPhoneIdiom && editorUIMode?.isLandscape != true
    }

    /// Canvas-coordinate frame of the visible pill chrome once anchored.
    /// `nil` when the layout cannot host the anchored pill (missing frames or
    /// no room above the timeline), in which case the caller falls back to
    /// the legacy lane placement.
    static func compactPillFrame(
        waveformFrame: CGRect?,
        bottomMenuFrame: CGRect?,
        buttonCount: Int = PlaybackShuttleGuideLayoutPolicy.transportButtonCount,
        trackpadTopY: CGFloat? = nil
    ) -> CGRect? {
        guard let waveformFrame, bottomMenuFrame != nil else { return nil }
        let geometry = compactGeometry(containerWidth: waveformFrame.width, buttonCount: buttonCount)
        let width = min(geometry.intrinsicWidth - geometry.outerPadding * 2,
                        max(0, waveformFrame.width - (geometry.barInset + geometry.outerPadding) * 2))
        let buttons = PhoneTransportButtonFlowLayoutPolicy.arrange(
            buttonCount: buttonCount,
            buttonSize: CGSize(width: compactTransportButtonSize, height: compactTransportButtonSize),
            spacing: geometry.buttonSpacing,
            availableWidth: width - geometry.innerPadding * 2
        )
        let height = buttons.size.height + transportChromeVerticalPadding * 2
        // IPHN019A1 stage 4: once the touch widget is measured the pill rides
        // the lane directly above it, so it no longer covers the subtitle list
        // that sits between the video and the waveform.
        let bottomY = trackpadTopY.map { $0 - gapAboveTrackpad } ?? (waveformFrame.minY - gapAboveTimeline)
        guard bottomY - height >= 0 else { return nil }
        return CGRect(
            x: waveformFrame.midX - width / 2,
            y: bottomY - height,
            width: width,
            height: height
        )
    }

    /// Upward lift for the transport inside the phone bottom bar so the pill's
    /// visible bottom edge lands on the anchor above the timeline. `nil` means
    /// the anchored placement is not viable and the caller keeps the legacy
    /// lane path.
    static func transportLift(
        waveformFrame: CGRect?,
        bottomMenuFrame: CGRect?,
        buttonCount: Int = PlaybackShuttleGuideLayoutPolicy.transportButtonCount,
        trackpadTopY: CGFloat? = nil
    ) -> CGFloat? {
        guard let pillFrame = compactPillFrame(
            waveformFrame: waveformFrame,
            bottomMenuFrame: bottomMenuFrame,
            buttonCount: buttonCount,
            trackpadTopY: trackpadTopY
        ), let bottomMenuFrame else { return nil }
        let restingVisiblePillBottomY = bottomMenuFrame.maxY
            - barBottomContentInset
            - transportChromeOuterPadding
        return max(0, restingVisiblePillBottomY - pillFrame.maxY)
    }
}

/// IPHN019A1 stage 2: on iPhone portrait the transport pill starts collapsed
/// to previous frame, split, play, pencil and next frame, plus the toggle that
/// expands it back to all nine transport buttons. Every action stays reachable
/// when expanded. Undo joins only while the keyboard covers the key column.
nonisolated enum PhoneTransportCompactActions {
    /// Previous, slice, play, pencil, next. Undo joins only while the keyboard
    /// covers the key column.
    static let collapsedButtonCount = 5
    static var expandedButtonCount: Int {
        PlaybackShuttleGuideLayoutPolicy.transportButtonCount
    }

    static func buttonCount(isExpanded: Bool, keepsUndo: Bool = false) -> Int {
        if isExpanded { return expandedButtonCount }
        return collapsedButtonCount + (keepsUndo ? 1 : 0)
    }
}

/// Phase 2 inline zoom strip: zoom +/- · window seconds · % render in one
/// compact strip directly under the timeline (below the global canvas) on the
/// restructured phone portrait surface. The strip reuses the existing zoom
/// actions and accessibility ids (`button.trackpad.zoom_in` …), so the
/// trackpad control column must not render its zoom row while the strip is
/// active — `toolbar.trackpad.zoom` stays unique. The iPad control column
/// (VideoTimelinePanels trackpad column) is untouched.
nonisolated enum PhoneTimelineZoomStripPresentation {
    /// 44pt boxes: the strip controls are primary touch controls on phone and
    /// must satisfy the shared minimum touch target
    /// (`TaptionControlMetrics.minimumTouchTargetHeight`, pinned by test).
    static let controlHitTarget: CGFloat = 44
    static let verticalPadding: CGFloat = 2
    static let controlFontSize: CGFloat = 11
    /// Stage 4: the zoom controls moved into a bottom corner of the touch
    /// widget (the side opposite the special column, which stays visible) at a
    /// much smaller size (owner request). The tools toggle shares it.
    static let compactControlSize: CGFloat = 22
    static let compactControlFontSize: CGFloat = 11
    /// The strip must not consume the touch widget below this remainder;
    /// when it would, the zoom controls stay in the control column instead.
    static let minimumRemainingTouchWidgetHeight: CGFloat = 44

    static var stripLaneHeight: CGFloat {
        controlHitTarget + verticalPadding * 2
    }

    /// Lane height reserved between the global canvas and the touch widget.
    /// 0 disables the strip (zoom controls remain in the control column).
    static func laneHeight(
        isPhoneIdiom: Bool,
        editorUIMode: EditorUIMode?,
        showsEmbeddedTouchControls: Bool,
        putsTouchWidgetAboveTimeline: Bool,
        trackpadHeight: CGFloat
    ) -> CGFloat {
        guard PhoneTransportPillPlacement.isActive(
            isPhoneIdiom: isPhoneIdiom,
            editorUIMode: editorUIMode
        ), showsEmbeddedTouchControls, !putsTouchWidgetAboveTimeline else {
            return 0
        }
        guard trackpadHeight >= stripLaneHeight + minimumRemainingTouchWidgetHeight else {
            return 0
        }
        return stripLaneHeight
    }
}
