import CoreGraphics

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
    /// `FooterVideoTransportControlsView` pads its pill chrome by 5pt on every
    /// side after the background is applied, so the lift has to clear that
    /// outer padding for the VISIBLE pill bottom to land on the anchor.
    static let transportChromeOuterPadding: CGFloat = 5
    /// The transport chrome's internal vertical padding around the button row.
    static let transportChromeVerticalPadding: CGFloat = 5
    /// Compact (phone-width) transport button size — one source of truth
    /// shared with `PhoneBottomMenuBarView`.
    static let compactTransportButtonSize: CGFloat = 58 * 0.7
    /// Compact transport button spacing shared with `PhoneBottomMenuBarView`.
    static let compactTransportButtonSpacing: CGFloat = 5 * 0.7
    /// `PhoneBottomMenuBarView` insets its content by this from the bar's
    /// bottom edge before any lift applies (compact and expanded share it).
    static let barBottomContentInset: CGFloat = 4 + 12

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
        bottomMenuFrame: CGRect?
    ) -> CGRect? {
        guard let waveformFrame, bottomMenuFrame != nil else { return nil }
        let height = compactVisiblePillHeight
        let bottomY = waveformFrame.minY - gapAboveTimeline
        guard bottomY - height >= 0 else { return nil }
        let intrinsicWidth = PlaybackShuttleGuideLayoutPolicy.transportIntrinsicWidth(
            buttonSize: compactTransportButtonSize,
            buttonSpacing: compactTransportButtonSpacing
        )
        let width = min(intrinsicWidth, waveformFrame.width)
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
        bottomMenuFrame: CGRect?
    ) -> CGFloat? {
        guard let pillFrame = compactPillFrame(
            waveformFrame: waveformFrame,
            bottomMenuFrame: bottomMenuFrame
        ), let bottomMenuFrame else { return nil }
        let restingVisiblePillBottomY = bottomMenuFrame.maxY
            - barBottomContentInset
            - transportChromeOuterPadding
        return max(0, restingVisiblePillBottomY - pillFrame.maxY)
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
