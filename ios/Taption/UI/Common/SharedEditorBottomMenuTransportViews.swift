import SwiftUI
import TaptionBottomMenuKit
import TaptionCoreEngine
import TaptionSpeechPolicy
import UIKit

enum PlaybackShuttleGuidePlacement {
    case above
    case below

    var alignment: Alignment {
        self == .above ? .top : .bottom
    }

    var verticalOffset: CGFloat {
        PlaybackShuttleGuideLayoutPolicy.verticalOffset(
            isAbove: self == .above
        )
    }
}

/// Pure geometry shared by the transport chrome and its shuttle guide.
///
/// The guide is an overlay, so it does not participate in the transport's
/// intrinsic measurement. Deriving its width from the same button count,
/// button size, spacing and chrome padding keeps both edges exact at every
/// compact/full-size call site. Its offset clears the complete guide height
/// plus a visible margin, making overlap impossible above or below.
nonisolated enum PlaybackShuttleGuideLayoutPolicy {
    static let transportButtonCount = 9
    static let transportHorizontalPadding = TaptionDesignMetrics.compactSpacing
    static let guideHeight: CGFloat = 38
    static let guideHorizontalInset: CGFloat = 16
    static let nonOverlapMargin: CGFloat = 6

    static func transportIntrinsicWidth(
        buttonSize: CGFloat,
        buttonSpacing: CGFloat
    ) -> CGFloat {
        CGFloat(transportButtonCount) * buttonSize
            + CGFloat(transportButtonCount - 1) * buttonSpacing
            + transportHorizontalPadding * 2
    }

    static func verticalOffset(isAbove: Bool) -> CGFloat {
        let distance = guideHeight + nonOverlapMargin
        return isAbove ? -distance : distance
    }

    static func tickX(index: Int, tickCount: Int, guideWidth: CGFloat) -> CGFloat {
        guard tickCount > 1 else { return guideWidth / 2 }
        let usableWidth = max(0, guideWidth - guideHorizontalInset * 2)
        return guideHorizontalInset
            + CGFloat(index) * usableWidth / CGFloat(tickCount - 1)
    }
}

/// The main playback transport owns the double-tap fast-search guide. A plain
/// completed pair stays visually quiet for transport I; the guide appears only
/// after horizontal travel has claimed the shuttle.
private struct PlaybackShuttleSpeedGuideView: View {
    let width: CGFloat
    @ObservedObject private var knobModeStore = TimelinePlayheadKnobModeStore.shared
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        if knobModeStore.playbackSearchMode == .fast
            || knobModeStore.isFastSearchTailHeld
            || knobModeStore.isShuttling {
            let activeMagnitude = knobModeStore.isShuttling
                ? abs(knobModeStore.shuttleRate)
                : 1
            let rates = TrackpadShuttleGesturePolicy.speedSteps(
                maximumRate: Double(editorInterfaceSettings.fastSearchMaximumRate)
            )
            let axisY = PlaybackShuttleGuideLayoutPolicy.guideHeight / 2
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(editorInterfaceSettings.palette.controlIslandBackground)

                Path { path in
                    let startX = PlaybackShuttleGuideLayoutPolicy.tickX(
                        index: 0,
                        tickCount: rates.count,
                        guideWidth: width
                    )
                    let endX = PlaybackShuttleGuideLayoutPolicy.tickX(
                        index: rates.count - 1,
                        tickCount: rates.count,
                        guideWidth: width
                    )
                    path.move(to: CGPoint(x: startX, y: axisY))
                    path.addLine(
                        to: CGPoint(
                            x: endX,
                            y: axisY
                        )
                    )
                }
                .stroke(
                    editorInterfaceSettings.palette.controlIslandPrimaryText,
                    lineWidth: 1
                )

                ForEach(Array(rates.enumerated()), id: \.offset) { index, rate in
                    let isActive = abs(activeMagnitude - rate) < 0.001
                    let x = PlaybackShuttleGuideLayoutPolicy.tickX(
                        index: index,
                        tickCount: rates.count,
                        guideWidth: width
                    )
                    let labelY: CGFloat = index.isMultiple(of: 2) ? 6 : 32
                    let color = isActive
                        ? editorInterfaceSettings.palette.playbackSearchModeAccent(.fast)
                        : editorInterfaceSettings.palette.controlIslandPrimaryText

                    Rectangle()
                        .fill(color)
                        .frame(width: isActive ? 2 : 1, height: isActive ? 12 : 8)
                        .position(x: x, y: axisY)

                    Text(Self.label(for: rate))
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(color)
                        .frame(width: 34, height: 11)
                        .position(x: x, y: labelY)
                }
            }
            .frame(
                width: width,
                height: PlaybackShuttleGuideLayoutPolicy.guideHeight
            )
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                appUILocalization.text(
                    "Double-tap, keep holding, then drag sideways for fast search"
                )
            )
            .accessibilityValue(Self.label(for: activeMagnitude))
            .accessibilityIdentifier("guide.video.shuttle_speed")
        }
    }

    private static func label(for rate: Double) -> String {
        String(format: "x%.1f", rate)
    }
}

/// PLAYRT1129: the playback-rate scale shown while playing faster or slower.
/// Same chrome as the fast-search guide; sliding sideways on the trackpad
/// moves the active tick within the chosen band.
private struct PlaybackRateGuideView: View {
    let width: CGFloat
    @ObservedObject private var rateStore = PlaybackRateStore.shared
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        if let direction = rateStore.direction {
            let rates = PlaybackRatePolicy.steps(for: direction)
            let axisY = PlaybackShuttleGuideLayoutPolicy.guideHeight / 2
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(editorInterfaceSettings.palette.controlIslandBackground)
                Path { path in
                    path.move(to: CGPoint(
                        x: PlaybackShuttleGuideLayoutPolicy.tickX(
                            index: 0, tickCount: rates.count, guideWidth: width),
                        y: axisY
                    ))
                    path.addLine(to: CGPoint(
                        x: PlaybackShuttleGuideLayoutPolicy.tickX(
                            index: rates.count - 1, tickCount: rates.count, guideWidth: width),
                        y: axisY
                    ))
                }
                .stroke(editorInterfaceSettings.palette.controlIslandPrimaryText, lineWidth: 1)
                ForEach(Array(rates.enumerated()), id: \.offset) { index, rate in
                    let isActive = abs(rateStore.rate - rate) < 0.001
                    let x = PlaybackShuttleGuideLayoutPolicy.tickX(
                        index: index, tickCount: rates.count, guideWidth: width)
                    let color = isActive
                        ? editorInterfaceSettings.palette.playbackSearchModeAccent(.fast)
                        : editorInterfaceSettings.palette.controlIslandPrimaryText
                    Rectangle()
                        .fill(color)
                        .frame(width: isActive ? 2 : 1, height: isActive ? 12 : 8)
                        .position(x: x, y: axisY)
                    Text(Self.label(for: rate))
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(color)
                        .frame(width: 40, height: 11)
                        .position(x: x, y: index.isMultiple(of: 2) ? 6 : 32)
                }
            }
            .frame(width: width, height: PlaybackShuttleGuideLayoutPolicy.guideHeight)
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(appUILocalization.text(AppUIStrings.playbackRateGuideLabel))
            .accessibilityValue(Self.label(for: rateStore.rate))
            .accessibilityIdentifier("guide.video.playback_rate")
        }
    }

    static func label(for rate: Float) -> String {
        String(format: "x%g", Double(rate))
    }
}

/// Carries one pencil-button admission ID into the synchronously invoked edit
/// toggle. Hardware F2 does not pass through this view, so the edit owner
/// creates its own ID when there is no pending button admission.
///
/// This is diagnostic state only. Editing state and responder ownership remain
/// canonical in `EditorCanvasView` and `EditorTextInputNavigationController`.
@MainActor
enum PencilEditEntryDiagnostics {
    private struct PendingButtonAdmission {
        let correlationID: UUID
        let beganAtContact: Bool
    }

    private struct BoundEditingTarget {
        let correlationID: UUID
        let segmentID: UUID
        let surface: String
    }

    private static var pendingButtonAdmission: PendingButtonAdmission?
    private static var boundEditingTarget: BoundEditingTarget?

    @discardableResult
    static func beginButtonContact(
        controlID: String,
        isEnabled: Bool,
        hasCallback: Bool
    ) -> UUID {
        let correlationID = UUID()
        pendingButtonAdmission = PendingButtonAdmission(
            correlationID: correlationID,
            beganAtContact: true
        )
        log(
            phase: "button_contact_began",
            correlationID: correlationID,
            source: "transport_button",
            fields: [
                "control_id": .string(controlID),
                "control_enabled_at_contact": .bool(isEnabled),
                "callback_present_at_contact": .bool(hasCallback),
                "hit_test_owner": .string("video_transport_button")
            ]
        )
        return correlationID
    }

    @discardableResult
    static func beginButtonAction(
        controlID: String,
        isEnabled: Bool,
        hasCallback: Bool
    ) -> UUID {
        let admission = pendingButtonAdmission ?? PendingButtonAdmission(
            correlationID: UUID(),
            beganAtContact: false
        )
        let correlationID = admission.correlationID
        pendingButtonAdmission = admission
        log(
            phase: "button_action_admitted",
            correlationID: correlationID,
            source: "transport_button",
            fields: [
                "control_id": .string(controlID),
                "edit_action_enabled": .bool(isEnabled),
                "callback_present": .bool(hasCallback),
                "contact_preceded_action": .bool(admission.beganAtContact),
                "hit_test_owner": .string("video_transport_button")
            ]
        )
        return correlationID
    }

    static func consumeCorrelationID(source: String) -> UUID {
        let acceptsButtonAdmission = source.contains("transport_pencil")
        let admission = acceptsButtonAdmission ? pendingButtonAdmission : nil
        let correlationID = admission?.correlationID ?? UUID()
        let origin: String
        if let admission {
            origin = admission.beganAtContact ? "transport_contact" : "button_action_fallback"
        } else {
            origin = "direct_action"
        }
        pendingButtonAdmission = nil
        log(
            phase: "action_invoked",
            correlationID: correlationID,
            source: source,
            fields: ["correlation_origin": .string(origin)]
        )
        return correlationID
    }

    static func bindEditingTarget(
        correlationID: UUID,
        segmentID: UUID,
        surface: String
    ) {
        boundEditingTarget = BoundEditingTarget(
            correlationID: correlationID,
            segmentID: segmentID,
            surface: surface
        )
        log(
            phase: "editing_target_bound",
            correlationID: correlationID,
            source: "edit_entry",
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "target_surface": .string(surface)
            ]
        )
    }

    static func correlationID(for segmentID: UUID) -> UUID? {
        guard boundEditingTarget?.segmentID == segmentID else { return nil }
        return boundEditingTarget?.correlationID
    }

    static func recordEditingRowMounted(
        segmentID: UUID,
        surface: String,
        accessibilityID: String
    ) {
        guard let target = boundEditingTarget,
              target.segmentID == segmentID else {
            return
        }
        log(
            phase: "editing_row_mounted",
            correlationID: target.correlationID,
            source: "text_input",
            fields: [
                "target_segment_id": .string(segmentID.uuidString),
                "target_surface": .string(surface),
                "bound_target_surface": .string(target.surface),
                "accessibility_id": .string(accessibilityID),
                "surface_matches_bound_target": .bool(target.surface == surface)
            ]
        )
    }

    static func clearBoundEditingTarget(correlationID: UUID? = nil) {
        if let correlationID,
           boundEditingTarget?.correlationID != correlationID {
            return
        }
        boundEditingTarget = nil
    }

    static func finishButtonDispatch(
        correlationID: UUID,
        controlID: String,
        callbackWasInvoked: Bool
    ) {
        if pendingButtonAdmission?.correlationID == correlationID {
            pendingButtonAdmission = nil
        }
        log(
            phase: callbackWasInvoked ? "button_callback_returned" : "button_callback_missing",
            correlationID: correlationID,
            source: "transport_button",
            fields: [
                "control_id": .string(controlID),
                "callback_invoked": .bool(callbackWasInvoked)
            ]
        )
    }

    static func log(
        phase: String,
        correlationID: UUID,
        source: String,
        fields additionalFields: [String: AutomationLogValue] = [:]
    ) {
        var fields: [String: AutomationLogValue] = [
            "trace_schema_version": .int(1),
            "input_kind": .string("editor_trace"),
            "screen": .string("editor"),
            "action": .string("edit_mode_toggle"),
            "phase": .string(phase),
            "source": .string(source),
            "edit_entry_correlation_id": .string(correlationID.uuidString)
        ]
        fields.merge(additionalFields, uniquingKeysWith: { _, new in new })
        InteractionDiagnosticsLogger.shared.log(
            "input_editor_trace",
            fields: fields,
            flush: true
        )
    }
}

struct FooterVideoTransportControlsView: View {
    let isVideoLoaded: Bool
    let isPlaying: Bool
    /// Retained for call-site compatibility. Boundary jumps are now always
    /// selection-independent and permanently use the clip-boundary yellow.
    var isClipEditTargetActive = false
    var compact = false
    var size: CGFloat? = nil
    let iconFontSize: CGFloat
    let buttonSpacing: CGFloat
    var maximumWidth: CGFloat? = nil
    var horizontalPadding: CGFloat? = nil
    var outerPadding: CGFloat? = nil
    let onJumpBackward: () -> Void
    let onStepBackwardFrame: () -> Void
    let onTogglePlayback: () -> Void
    let onTabTiming: () -> Void
    let onStepForwardFrame: () -> Void
    let onJumpForward: () -> Void
    var onSlice: () -> Void = {}
    var isSliceEnabled: Bool = false
    var isSliceMergeAction = false
    var onToggleSliceTarget: (() -> Void)? = nil
    /// Owner (08-02, KEYBOARD_INPUT_SCENES.md): the pencil is the only
    /// bidirectional edit control — tap to edit the playhead segment, tap again
    /// to commit and exit. Hardware F2 is entry-only.
    /// Owner 2026-07-25: the pencil sat immediately right of the play button in
    /// every mode. Owner 2026-09-18: the owner swapped the pencil and the
    /// tab-timing ("I") control, so the order is now play → "I" → pencil in
    /// every mode. Both still sit right of the play button.
    var isEditActionEnabled: Bool = false
    var isEditModeActive: Bool = false
    var onToggleEditMode: (() -> Void)? = nil
    /// Owner 2026-07-31: eraser button right of the scissors — tap deletes the
    /// visible clip/subtitle target and a deliberate hold switches that target.
    /// Both routes only wire existing playhead-target delete commands.
    var isEraseClipActionEnabled: Bool = false
    var isEraseSubtitleActionEnabled: Bool = false
    var onEraseClipSegment: (() -> Void)? = nil
    var onEraseSubtitleSegment: (() -> Void)? = nil
    var onEraserTargetChanged: ((TimelineSliceEditTarget) -> Void)? = nil
    /// Main footer only. Top placement puts the guide below the transport;
    /// bottom/keyboard placement puts it above. Edit-mode transports omit it.
    var shuttleGuidePlacement: PlaybackShuttleGuidePlacement? = nil
    /// Owner 07-29 reposition mode. `nil` disables the whole feature for this
    /// instance — the landscape edit-mode transport passes nothing, so edit mode
    /// keeps its keyboard-edge placement untouched.
    var repositionPlan: WidgetRepositionDragPlan? = nil
    /// IPHN019A1 stage 2: the iPhone portrait pill. Collapsed it keeps
    /// previous frame, split, play, pencil, next frame and undo plus the
    /// expand toggle; expanded it shows every transport button again. iPad
    /// and landscape callers leave this off and see the full transport.
    var phoneCompactActions = false
    var onUndo: (() -> Void)? = nil
    @ObservedObject private var phoneToolsStore = PhoneEditorToolsExpansionStore.shared
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.displayScale) private var displayScale
    @ObservedObject private var repositionController = EditorWidgetRepositionController.shared
    @ObservedObject private var knobModeStore = TimelinePlayheadKnobModeStore.shared
    @ObservedObject private var rateStore = PlaybackRateStore.shared
    @State private var repositionTranslation: CGFloat = 0
    /// The eraser target is persisted in `EditorInterfaceSettings`; the local
    /// override only bridges the frame between a long-press toggle and the
    /// settings round trip.
    @State private var eraseTargetOverride: TimelineSliceEditTarget?

    private var eraseTarget: TimelineSliceEditTarget {
        get { eraseTargetOverride ?? editorInterfaceSettings.playheadEraserTarget }
        nonmutating set { eraseTargetOverride = newValue }
    }

    private var showsFullTransport: Bool {
        !phoneCompactActions || phoneToolsStore.isExpanded
    }

    private var isRepositionActive: Bool {
        repositionPlan != nil && repositionController.isActive(.playbackWidget)
    }

    private var repositionPreviewOffset: CGFloat {
        guard isRepositionActive, let repositionPlan else { return 0 }
        return repositionPlan.previewOffset(translation: repositionTranslation)
    }

    @ViewBuilder
    private func repositionGuides(_ plan: WidgetRepositionDragPlan) -> some View {
        ForEach(plan.destinations.indices, id: \.self) { index in
            let destination = plan.destinations[index]
            WidgetRepositionDestinationGuide(
                axis: .vertical,
                offset: destination.offset - repositionPreviewOffset,
                isSnapped: repositionController.snapState == .snapped
                    && repositionController.candidateIndex == index,
                displayScale: displayScale
            )
        }
    }

    private var resolvedButtonSize: CGFloat {
        size ?? (compact ? 30 : 32)
    }

    private var transportIntrinsicWidth: CGFloat {
        let width = PlaybackShuttleGuideLayoutPolicy.transportIntrinsicWidth(
            buttonSize: resolvedButtonSize,
            buttonSpacing: buttonSpacing
        ) - PlaybackShuttleGuideLayoutPolicy.transportHorizontalPadding * 2 + resolvedHorizontalPadding * 2
        return maximumWidth.map {
            min(width, $0 - resolvedOuterPadding * 2)
        } ?? width
    }

    private var resolvedHorizontalPadding: CGFloat {
        horizontalPadding ?? PlaybackShuttleGuideLayoutPolicy.transportHorizontalPadding
    }

    private var resolvedOuterPadding: CGFloat {
        outerPadding ?? WidgetRepositionGesturePolicy.transportOuterPadding
    }

    private var buttonLayout: AnyLayout {
        guard let maximumWidth else { return AnyLayout(HStackLayout(spacing: buttonSpacing)) }
        return AnyLayout(PhoneTransportButtonFlowLayout(
            width: maximumWidth - (resolvedHorizontalPadding + resolvedOuterPadding) * 2,
            spacing: buttonSpacing
        ))
    }

    /// The transport presents the engaged fast-search guide on its existing
    /// collision-safe side. Pending double taps and precise search do not use
    /// this guide.
    private var activeSpeedGuidePlacement: PlaybackShuttleGuidePlacement? {
        guard knobModeStore.playbackSearchMode == .fast
                || knobModeStore.isFastSearchTailHeld
                || knobModeStore.isShuttling else {
            return nil
        }
        return shuttleGuidePlacement
    }

    private var playbackSearchModeAccent: Color {
        editorInterfaceSettings.palette.playbackSearchModeAccent(
            knobModeStore.playbackSearchMode
        )
    }

    /// PLAYRT1129: the faster/slower buttons show only on the main footer
    /// transport while playing, on its collision-safe side.
    private var rateControlPlacement: PlaybackShuttleGuidePlacement? {
        guard isPlaying, isVideoLoaded else { return nil }
        return shuttleGuidePlacement
    }

    private var rateGuidePlacement: PlaybackShuttleGuidePlacement? {
        guard rateStore.direction != nil else { return nil }
        return rateControlPlacement
    }


    var body: some View {
        buttonLayout {
            if showsFullTransport {
                VideoTransportButton(
                    title: "<<",
                    symbolName: "backward.fill",
                    accessibilityID: "button.video.prevCut",
                    isEnabled: isVideoLoaded,
                    accentColor: editorInterfaceSettings.palette.playbackJumpInk,
                    showsAccent: true,
                    size: resolvedButtonSize,
                    iconFontSize: iconFontSize,
                    iconScale: 0.62,
                    action: onJumpBackward
                )
            }
            VideoTransportButton(
                title: "<",
                symbolName: "chevron.left",
                accessibilityID: "button.video.prevFrame",
                isEnabled: isVideoLoaded,
                playbackState: isPlaying,
                inactiveIconColor: editorInterfaceSettings.palette.playbackStepInk,
                size: resolvedButtonSize,
                iconFontSize: iconFontSize,
                iconScale: 0.66,
                longPressAction: onStepBackwardFrame,
                action: onStepBackwardFrame
            )
            VideoTransportButton(
                title: isSliceMergeAction
                    ? appUILocalization.text(AppUIStrings.mergeClipsAtPlayheadTitle)
                    : "✂",
                symbolName: "scissors",
                accessibilityID: "button.video.slice",
                isEnabled: isSliceEnabled,
                // A5: subtitle=blue / clip=yellow. The button resolves the
                // tint from its OWN environment (flag below) instead of a
                // parent-computed color: a device run showed the passed color
                // not tracking a settings change, and a leaf environment read
                // re-renders regardless of which ancestor re-evaluated.
                showsAccent: true,
                tintFollowsPlayheadSliceAction: true,
                showsClipMergeIcon: isSliceMergeAction,
                size: resolvedButtonSize,
                iconFontSize: iconFontSize,
                iconScale: 0.64,
                longPressToggle: onToggleSliceTarget,
                action: onSlice
            )
            if showsFullTransport {
                VideoTransportButton(
                    title: appUILocalization.text(AppUIStrings.videoTransportEraserMenuTitle),
                    symbolName: nil,
                    accessibilityID: "button.video.erase",
                    isEnabled: eraseTarget == .clip
                        ? isEraseClipActionEnabled
                        : isEraseSubtitleActionEnabled,
                    showsAccent: true,
                    eraserTarget: eraseTarget,
                    size: resolvedButtonSize,
                    iconFontSize: iconFontSize,
                    iconScale: 0.64,
                    longPressToggle: {
                        let nextTarget = eraseTarget.toggled
                        eraseTarget = nextTarget
                        onEraserTargetChanged?(nextTarget)
                    },
                    action: {
                        switch eraseTarget {
                        case .clip:
                            onEraseClipSegment?()
                        case .subtitle:
                            onEraseSubtitleSegment?()
                        }
                    }
                )
            }
            VideoTransportButton(
                title: isPlaying ? "||" : "▶",
                symbolName: isPlaying ? "pause.fill" : "play.fill",
                accessibilityID: "button.video.playPause",
                isEnabled: isVideoLoaded,
                playbackState: isPlaying,
                accentColor: playbackSearchModeAccent,
                filledAccentInkColor: isPlaying
                    ? editorInterfaceSettings.palette.playbackStopInk
                    : editorInterfaceSettings.palette.playbackPlayInk,
                showsAccent: true,
                // Owner batch 2026-08-04 #9d: play/pause is the one
                // accent-filled control inside the transport pill.
                fillsAccentBackground: true,
                size: resolvedButtonSize,
                iconFontSize: iconFontSize,
                iconScale: 0.70,
                iconScaleX: knobModeStore.playbackSearchMode.playIconScale.width,
                iconScaleY: knobModeStore.playbackSearchMode.playIconScale.height,
                longPressToggle: knobModeStore.cyclePlaybackSearchMode,
                action: onTogglePlayback
            )
            // PLAYRT1129: the faster/slower stack draws in the editor canvas
            // root (`PlaybackRateControlsOverlay`), above the trackpad, so it
            // stays touchable outside the bottom-menu band.
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(
                        key: PlaybackRateControlAnchorKey.self,
                        value: rateControlPlacement.map {
                            PlaybackRateControlAnchor(
                                playButtonFrame: proxy.frame(in: .global),
                                isAbove: $0 == .above,
                                spacingScale: buttonSpacing / max(1, resolvedButtonSize),
                                iconFontScale: iconFontSize / max(1, resolvedButtonSize),
                                buttonInsetScale: WidgetRepositionGesturePolicy.transportInnerVerticalPadding
                                    / max(1, resolvedButtonSize),
                                fastGuideVisible: activeSpeedGuidePlacement != nil
                            )
                        }
                    )
                }
            }
            if showsFullTransport {
                VideoTransportButton(
                    title: "I",
                    symbolName: nil,
                    accessibilityID: "button.video.tabTiming",
                    isEnabled: isVideoLoaded,
                    firesActionOnTouchDown: true,
                    showsTabTimingIcon: true,
                    showsAccent: false,
                    inactiveIconColor: editorInterfaceSettings.palette.playbackAlignHereInk,
                    size: resolvedButtonSize,
                    iconFontSize: iconFontSize,
                    iconScale: 0.72,
                    action: onTabTiming
                )
            }
            VideoTransportButton(
                title: "✎",
                // WCAG 1.4.1: the mode is not colour-only; edit mode swaps the
                // glyph to the filled circle variant.
                symbolName: isEditModeActive ? "pencil.circle.fill" : "pencil",
                accessibilityID: "button.video.editSubtitle",
                isEnabled: isEditActionEnabled,
                // Normal and edit mode use the theme's authored contrasting
                // pair so the same button communicates its two actions.
                accentColor: editorInterfaceSettings.palette.pencilEditInk,
                showsAccent: isEditModeActive,
                inactiveIconColor: editorInterfaceSettings.palette.pencilNormalInk,
                size: resolvedButtonSize,
                iconFontSize: iconFontSize,
                iconScale: 0.66,
                onContactBegan: {
                    PencilEditEntryDiagnostics.beginButtonContact(
                        controlID: "button.video.editSubtitle",
                        isEnabled: isEditActionEnabled,
                        hasCallback: onToggleEditMode != nil
                    )
                },
                action: {
                    let correlationID = PencilEditEntryDiagnostics.beginButtonAction(
                        controlID: "button.video.editSubtitle",
                        isEnabled: isEditActionEnabled,
                        hasCallback: onToggleEditMode != nil
                    )
                    let callbackWasInvoked = onToggleEditMode != nil
                    onToggleEditMode?()
                    PencilEditEntryDiagnostics.finishButtonDispatch(
                        correlationID: correlationID,
                        controlID: "button.video.editSubtitle",
                        callbackWasInvoked: callbackWasInvoked
                    )
                }
            )
            .accessibilityAddTraits(isEditModeActive ? .isSelected : [])
            VideoTransportButton(
                title: ">",
                symbolName: "chevron.right",
                accessibilityID: "button.video.nextFrame",
                isEnabled: isVideoLoaded,
                playbackState: isPlaying,
                inactiveIconColor: editorInterfaceSettings.palette.playbackStepInk,
                size: resolvedButtonSize,
                iconFontSize: iconFontSize,
                iconScale: 0.66,
                longPressAction: onStepForwardFrame,
                action: onStepForwardFrame
            )
            if showsFullTransport {
                VideoTransportButton(
                    title: ">>",
                    symbolName: "forward.fill",
                    accessibilityID: "button.video.nextCut",
                    isEnabled: isVideoLoaded,
                    accentColor: editorInterfaceSettings.palette.playbackJumpInk,
                    showsAccent: true,
                    size: resolvedButtonSize,
                    iconFontSize: iconFontSize,
                    iconScale: 0.62,
                    action: onJumpForward
                )
            }
            if phoneCompactActions, !phoneToolsStore.isExpanded, let onUndo {
                VideoTransportButton(
                    title: appUILocalization.text("Undo"),
                    symbolName: "arrow.uturn.backward",
                    accessibilityID: "button.video.undo",
                    isEnabled: isVideoLoaded,
                    inactiveIconColor: editorInterfaceSettings.palette.playbackStepInk,
                    size: resolvedButtonSize,
                    iconFontSize: iconFontSize,
                    iconScale: 0.62,
                    action: onUndo
                )
                .accessibilityLabel(appUILocalization.text("Undo"))
            }
        }
        .gesture(
            VideoTransportTouchLifecycleGesture { phase, _, _ in
                guard phase == .multitouch || phase == .cancelled else { return }
                NotificationCenter.default.post(
                    name: .taptionVideoTransportMultitouchCancelled,
                    object: nil
                )
            }
        )
        .padding(
            .horizontal,
            resolvedHorizontalPadding
        )
        .padding(
            .vertical,
            WidgetRepositionGesturePolicy.transportInnerVerticalPadding
        )
        .onChange(of: editorInterfaceSettings.playheadEraserTarget) { _, _ in
            eraseTargetOverride = nil
        }
        // Owner batch 2026-08-04 #9d: one floating transport pill — the shared
        // card corner radius and a neutral hairline replace the resting accent
        // outline, so the theme accent stays reserved for the play control
        // (and the reposition mode indicator below). Padding, sizes and hit
        // targets are untouched.
        .background(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
                .fill(editorInterfaceSettings.palette.controlIslandBackground)
                .overlay(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                        style: .continuous
                    )
                        .stroke(
                            isRepositionActive
                                // The activated border is the mode indicator, so
                                // it uses the full-strength theme accent rather
                                // than the resting neutral hairline.
                                ? editorInterfaceSettings.palette.controlAccentA
                                : editorInterfaceSettings.palette.cardBorder,
                            lineWidth: isRepositionActive ? 2 : 1
                        )
                )
        )
        .shadow(
            color: editorInterfaceSettings.palette.floatingCardShadow,
            radius: TaptionDesignMetrics.cardShadowRadius,
            y: TaptionDesignMetrics.cardShadowOffsetY
        )
        .background {
            GeometryReader { proxy in
                Color.clear.preference(
                    key: PlaybackTransportFramePreferenceKey.self,
                    value: [proxy.frame(in: .global)]
                )
            }
        }
        .overlay(
            alignment: activeSpeedGuidePlacement?.alignment ?? .center
        ) {
            if let activeSpeedGuidePlacement {
                PlaybackShuttleSpeedGuideView(width: transportIntrinsicWidth)
                    .offset(y: activeSpeedGuidePlacement.verticalOffset)
            }
        }
        .overlay(alignment: rateGuidePlacement?.alignment ?? .center) {
            if let rateGuidePlacement {
                PlaybackRateGuideView(width: transportIntrinsicWidth)
                    .offset(y: PlaybackRateButtonLayoutPolicy.guideOffset(
                        isAbove: rateGuidePlacement == .above,
                        buttonSize: resolvedButtonSize,
                        spacing: buttonSpacing,
                        fastGuideVisible: activeSpeedGuidePlacement != nil
                    ))
            }
        }
        .overlay {
            if isRepositionActive, let plan = repositionPlan {
                repositionGuides(plan)
            }
        }
        .modifier(
            WidgetRepositionDragModifier(
                isActive: isRepositionActive,
                translation: { $0.height },
                plan: repositionPlan,
                controller: repositionController,
                onTranslationChanged: { repositionTranslation = $0 }
            )
        )
        .offset(y: repositionPreviewOffset)
        .padding(resolvedOuterPadding)
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("group.video.transport")
    }
}

private struct PhoneTransportButtonFlowLayout: Layout {
    let width: CGFloat
    let spacing: CGFloat

    private func arrangement(_ subviews: Subviews) -> PhoneTransportButtonFlowLayoutPolicy.Arrangement {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        return PhoneTransportButtonFlowLayoutPolicy.arrange(
            buttonCount: sizes.count,
            buttonSize: CGSize(width: sizes.map(\.width).max() ?? 0,
                               height: sizes.map(\.height).max() ?? 0),
            spacing: spacing, availableWidth: width
        )
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrangement(subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = arrangement(subviews).frames
        for (index, subview) in subviews.enumerated() {
            let frame = frames[index]
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                          anchor: .topLeading, proposal: ProposedViewSize(frame.size))
        }
    }
}

/// The cut target is part of the scissors glyph itself, not only its tint:
/// clip mode shows scissors entering a perforated film strip halfway, while
/// subtitle mode shows the same blades entering an `A`. This remains a light
/// vector-only leaf so normal and software-keyboard transports share one crisp
/// icon at every display scale.
private struct TransportScissorsModeIcon: View {
    let target: TimelineSliceEditTarget
    let size: CGFloat

    var body: some View {
        ZStack {
            switch target {
            case .clip:
                TransportFilmCutTargetGlyph()
                    .frame(width: size * 0.96, height: size * 0.48)
                    .offset(x: size * 0.08, y: -size * 0.18)
            case .subtitle:
                Text(verbatim: "A")
                    .font(.system(size: size * 0.80, weight: .black, design: .rounded))
                    .offset(x: size * 0.12, y: -size * 0.13)
            }

            Image(systemName: "scissors")
                .font(.system(size: size * 0.56, weight: .bold))
                .rotationEffect(.degrees(-32))
                .offset(x: -size * 0.18, y: size * 0.24)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Timing alignment glyph drawn as inward arrows around a central `I`.
/// It is a vector instead of text so every theme and device uses one stroke
/// weight and the requested `-> I <-` direction remains unambiguous.
private struct TransportTabTimingIcon: View {
    let size: CGFloat

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            let centerY = height / 2
            let lineWidth = max(1.3, size * 0.09)
            Path { path in
                let leftTip = width * 0.36
                path.move(to: CGPoint(x: width * 0.04, y: centerY))
                path.addLine(to: CGPoint(x: leftTip, y: centerY))
                path.move(to: CGPoint(x: leftTip, y: centerY))
                path.addLine(to: CGPoint(x: width * 0.25, y: height * 0.34))
                path.move(to: CGPoint(x: leftTip, y: centerY))
                path.addLine(to: CGPoint(x: width * 0.25, y: height * 0.66))

                let rightTip = width * 0.64
                path.move(to: CGPoint(x: width * 0.96, y: centerY))
                path.addLine(to: CGPoint(x: rightTip, y: centerY))
                path.move(to: CGPoint(x: rightTip, y: centerY))
                path.addLine(to: CGPoint(x: width * 0.75, y: height * 0.34))
                path.move(to: CGPoint(x: rightTip, y: centerY))
                path.addLine(to: CGPoint(x: width * 0.75, y: height * 0.66))

                // Original center stroke was 0.50h. A centered 30% increase is
                // 0.65h, so each end moves outward by 0.075h. Arrow geometry,
                // gaps, stroke width, icon bounds, and hit target stay fixed.
                let centerStrokeHalfHeight = height * 0.325
                let centerStrokeTop = centerY - centerStrokeHalfHeight
                let centerStrokeBottom = centerY + centerStrokeHalfHeight
                path.move(to: CGPoint(x: width * 0.50, y: centerStrokeTop))
                path.addLine(to: CGPoint(x: width * 0.50, y: centerStrokeBottom))
                path.move(to: CGPoint(x: width * 0.44, y: centerStrokeTop))
                path.addLine(to: CGPoint(x: width * 0.56, y: centerStrokeTop))
                path.move(to: CGPoint(x: width * 0.44, y: centerStrokeBottom))
                path.addLine(to: CGPoint(x: width * 0.56, y: centerStrokeBottom))
            }
            .stroke(style: StrokeStyle(
                lineWidth: lineWidth,
                lineCap: .round,
                lineJoin: .round
            ))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct TransportFilmCutTargetGlyph: View {
    var body: some View {
        GeometryReader { proxy in
            let holeSize = max(1.2, proxy.size.height * 0.13)
            ZStack {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .stroke(lineWidth: max(1, proxy.size.height * 0.09))

                filmPerforations(holeSize: holeSize)
                    .offset(y: -proxy.size.height * 0.29)
                filmPerforations(holeSize: holeSize)
                    .offset(y: proxy.size.height * 0.29)

                // The slit stops at the film's midpoint: the blades below have
                // entered the film, but the upper half is visibly still joined.
                Path { path in
                    path.move(
                        to: CGPoint(
                            x: proxy.size.width / 2,
                            y: proxy.size.height
                        )
                    )
                    path.addLine(
                        to: CGPoint(
                            x: proxy.size.width / 2,
                            y: proxy.size.height / 2
                        )
                    )
                }
                .stroke(style: StrokeStyle(
                    lineWidth: max(1, proxy.size.height * 0.10),
                    lineCap: .round
                ))
            }
        }
    }

    private func filmPerforations(holeSize: CGFloat) -> some View {
        HStack(spacing: holeSize * 1.08) {
            ForEach(0..<5, id: \.self) { _ in
                Circle()
                    .fill()
                    .frame(width: holeSize, height: holeSize)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

nonisolated enum VideoTransportHoldAccelerationPolicy {
    static func repeatIntervalNanoseconds(repeatTick: Int) -> UInt64 {
        switch max(0, repeatTick) {
        case 0..<8:
            return 70_000_000
        case 8..<24:
            return 42_000_000
        case 24..<48:
            return 25_000_000
        default:
            return 14_000_000
        }
    }
}

private extension Notification.Name {
    static let taptionVideoTransportMultitouchCancelled = Notification.Name(
        "taption.videoTransport.multitouchCancelled"
    )
}

/// Fast scan is valid only while the press that qualified the hold is still
/// active. Keep the admission rule UI-free so late recognizer callbacks and
/// competing touches have a deterministic regression boundary.
nonisolated enum VideoTransportHoldLifecyclePolicy {
    static func acceptsContact(isPressActive: Bool) -> Bool {
        !isPressActive
    }

    static func ownsPress(
        activePressToken: String?,
        candidatePressToken: String?,
        isPressActive: Bool
    ) -> Bool {
        isPressActive
            && activePressToken != nil
            && activePressToken == candidatePressToken
    }

    static func canStartFastScan(
        isEnabled: Bool,
        hasLongPressAction: Bool,
        isPressActive: Bool,
        hasActivePressToken: Bool,
        hasRepeatTask: Bool,
        hasSingleNativeTouch: Bool = true
    ) -> Bool {
        isEnabled
            && hasLongPressAction
            && isPressActive
            && hasActivePressToken
            && hasSingleNativeTouch
            && !hasRepeatTask
    }

    static func canStartModeToggle(
        isPressActive: Bool,
        hasActivePressToken: Bool,
        hasSingleNativeTouch: Bool
    ) -> Bool {
        isPressActive && hasActivePressToken && hasSingleNativeTouch
    }
}

nonisolated enum VideoTransportNativeTouchPhase {
    case began
    case ended
    case cancelled
    case multitouch
}

nonisolated enum VideoTransportNativeTouchLifecyclePolicy {
    static func activeTouchIDs(
        phase: VideoTransportNativeTouchPhase,
        currentTouchIDs: Set<ObjectIdentifier>,
        eventTouchIDs: Set<ObjectIdentifier>
    ) -> Set<ObjectIdentifier> {
        switch phase {
        case .began:
            return currentTouchIDs.union(eventTouchIDs)
        case .ended:
            return currentTouchIDs.subtracting(eventTouchIDs)
        case .cancelled, .multitouch:
            return []
        }
    }

    static func cancelsRepeat(
        phase: VideoTransportNativeTouchPhase,
        currentTouchIDs: Set<ObjectIdentifier>,
        eventTouchIDs: Set<ObjectIdentifier>,
        activeTouchCount: Int
    ) -> Bool {
        switch phase {
        case .began:
            return activeTouchCount != 1
                || !currentTouchIDs.isEmpty
                || eventTouchIDs.count != 1
        case .ended, .cancelled:
            return true
        case .multitouch:
            return activeTouchCount > 1
                || currentTouchIDs.count > 1
                || eventTouchIDs.count > 1
        }
    }
}

private struct VideoTransportTouchLifecycleGesture: UIGestureRecognizerRepresentable {
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }
    }

    let onPhase: (
        VideoTransportNativeTouchPhase,
        Set<ObjectIdentifier>,
        Int
    ) -> Void

    func makeCoordinator(
        converter: CoordinateSpaceConverter
    ) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(
        context: Context
    ) -> VideoTransportTouchLifecycleRecognizer {
        let recognizer = VideoTransportTouchLifecycleRecognizer()
        recognizer.delegate = context.coordinator
        recognizer.cancelsTouchesInView = false
        recognizer.delaysTouchesBegan = false
        recognizer.delaysTouchesEnded = false
        recognizer.onPhase = onPhase
        return recognizer
    }

    func updateUIGestureRecognizer(
        _ recognizer: VideoTransportTouchLifecycleRecognizer,
        context: Context
    ) {
        recognizer.onPhase = onPhase
    }
}

private final class VideoTransportTouchLifecycleRecognizer: UIGestureRecognizer {
    var onPhase: (
        VideoTransportNativeTouchPhase,
        Set<ObjectIdentifier>,
        Int
    ) -> Void = { _, _, _ in }
    private var activeTouches: Set<UITouch> = []

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        let previousTouchCount = activeTouches.count
        activeTouches.formUnion(touches)
        let phase: VideoTransportNativeTouchPhase
        if previousTouchCount > 0 || activeTouches.count > 1 {
            phase = .multitouch
            let touchIDs = Set(activeTouches.map { ObjectIdentifier($0) })
            onPhase(phase, touchIDs, activeTouches.count)
            activeTouches.removeAll()
            state = .cancelled
            return
        }
        phase = .began
        onPhase(
            phase,
            Set(activeTouches.map { ObjectIdentifier($0) }),
            activeTouches.count
        )
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        activeTouches.formUnion(touches)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        let endingTouches = activeTouches.intersection(touches)
        activeTouches.subtract(endingTouches)
        let endingTouchIDs = Set(endingTouches.map { ObjectIdentifier($0) })
        onPhase(.ended, endingTouchIDs, activeTouches.count)
        if activeTouches.isEmpty {
            state = .ended
        } else {
            // A partial end is not a valid single-press lifecycle for repeat.
            onPhase(
                .cancelled,
                Set(activeTouches.map { ObjectIdentifier($0) }),
                activeTouches.count
            )
            activeTouches.removeAll()
            state = .cancelled
        }
    }

    override func touchesCancelled(
        _ touches: Set<UITouch>,
        with event: UIEvent?
    ) {
        let cancelledTouchIDs = Set(activeTouches.map { ObjectIdentifier($0) })
        activeTouches.removeAll()
        onPhase(.cancelled, cancelledTouchIDs, 0)
        state = .cancelled
    }

    override func reset() {
        if !activeTouches.isEmpty {
            let activeTouchIDs = Set(activeTouches.map { ObjectIdentifier($0) })
            onPhase(.cancelled, activeTouchIDs, 0)
        }
        activeTouches.removeAll()
        super.reset()
    }
}

/// Attaches the 1s reposition hold ONLY when there is an action to run.
///
/// This is deliberately a conditional modifier rather than a
/// `.simultaneousGesture(..., including:)` mask: a button with no reposition
/// action must end up with exactly the view tree it had before this feature, so
/// the existing holds cannot regress. `including: .none` would still insert a
/// gesture node into the hierarchy.
struct WidgetRepositionHoldModifier: ViewModifier {
    let action: (() -> Void)?

    func body(content: Content) -> some View {
        if let action {
            content.simultaneousGesture(
                LongPressGesture(
                    minimumDuration: WidgetRepositionGesturePolicy.activationHoldSeconds,
                    maximumDistance: 24
                )
                .onEnded { _ in action() },
                including: .all
            )
        } else {
            content
        }
    }
}

struct VideoTransportButton: View {
    let title: String
    let symbolName: String?
    let accessibilityID: String
    let isEnabled: Bool
    /// A repeatable transport action must stop when playback changes, even if
    /// the state change came from another input route (for example Space).
    var playbackState: Bool? = nil
    var firesActionOnTouchDown = false
    var showsTabTimingIcon = false
    var accentColor: Color? = nil
    var filledAccentInkColor: Color? = nil
    var showsAccent = false
    /// Owner batch 2026-08-04 #9d: the play/pause control is the transport's
    /// single accent-FILLED button — a full `accentPrimary` background with the
    /// palette's high-contrast on-accent glyph. Every other button keeps the
    /// quiet island fill. Visual only: size, hit target and gestures are
    /// byte-identical, and the disabled state falls back to the standard path.
    var fillsAccentBackground = false
    /// Optional mode-off tint authored by the current theme.
    var inactiveIconColor: Color? = nil
    /// Resolve the accent from this button's own environment settings so a
    /// two-action control follows its theme-authored contrasting pair even
    /// when an ancestor's body did not re-evaluate.
    var tintFollowsPlayheadSliceAction = false
    var showsClipMergeIcon = false
    var eraserTarget: TimelineSliceEditTarget? = nil
    let size: CGFloat
    let iconFontSize: CGFloat
    var iconScale: CGFloat = 1
    var iconScaleX: CGFloat = 1
    var iconScaleY: CGFloat = 1
    /// Optional diagnostic-only contact hook. It shares the established
    /// touch-lifecycle recognizer below; adding a second zero-distance drag to
    /// the pencil made physical Button release arbitration unreliable.
    var onContactBegan: (() -> Void)? = nil
    var longPressAction: (() -> Void)? = nil
    var longPressToggle: (() -> Void)? = nil
    /// Owner 08-15: a 1s hold is attached only to the `<<` / `>>` boundary-jump
    /// buttons. Play is reserved for search-mode selection; frame-step,
    /// scissors, eraser and I never receive this recognizer.
    var repositionLongPressAction: (() -> Void)? = nil
    let action: () -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var repeatTask: Task<Void, Never>?
    @State private var suppressReleaseTap = false
    @State private var pressLifecycleIsActive = false
    @State private var activeTouchSequenceID: String?
    @State private var nativeTouchIDs: Set<ObjectIdentifier> = []
    @GestureState private var isTouchGestureActive = false

    var body: some View {
        Button {
            if suppressReleaseTap {
                suppressReleaseTap = false
            } else if isEnabled {
                if accessibilityID == "button.video.playPause"
                    || accessibilityID == "button.video_panel.fullscreen_play_pause" {
                    NotificationCenter.default.post(
                        name: .taptionPlaybackInteractionRequested,
                        object: nil
                    )
                }
                // Mode-toggle buttons stay interactive while the tap action
                // is unavailable (see .disabled below), so the tap itself is
                // gated here instead.
                action()
            }
        } label: {
            Group {
                if showsClipMergeIcon {
                    Image(systemName: "rectangle.stack.badge.plus")
                        .font(.system(size: iconFontSize * iconScale, weight: .semibold))
                } else if tintFollowsPlayheadSliceAction {
                    TransportScissorsModeIcon(
                        target: editorInterfaceSettings.playheadSliceAction,
                        size: iconFontSize * iconScale
                    )
                } else if let eraserTarget {
                    TransportEraserModeIcon(
                        target: eraserTarget,
                        size: iconFontSize * iconScale
                    )
                } else if showsTabTimingIcon {
                    TransportTabTimingIcon(size: iconFontSize * iconScale)
                } else if let symbolName {
                    Image(systemName: symbolName)
                        .font(.system(size: iconFontSize * iconScale, weight: .semibold))
                } else {
                    Text(title)
                        .font(.system(
                            size: iconFontSize * iconScale,
                            weight: .semibold
                        ))
                }
            }
            .foregroundStyle(iconColor)
            .scaleEffect(x: iconScaleX, y: iconScaleY)
            .frame(width: size, height: size)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(
                    cornerRadius: min(
                        TaptionDesignMetrics.controlCornerRadius,
                        size * 0.28
                    ),
                    style: .continuous
                )
                .fill(
                    fillsAccentBackground && isEnabled
                        ? (resolvedAccentColor
                            ?? editorInterfaceSettings.palette.playbackPlayAccent)
                        : showsAccent
                            ? editorInterfaceSettings.palette.controlIslandSelectedFill
                            : editorInterfaceSettings.palette.controlIslandSubtleFill
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: min(
                        TaptionDesignMetrics.controlCornerRadius,
                        size * 0.28
                    ),
                    style: .continuous
                )
                    .stroke(strokeColor, lineWidth: 1)
            )
            .accessibilityIdentifier(accessibilityID)
        }
        .buttonStyle(.plain)
        .gesture(
            VideoTransportTouchLifecycleGesture { phase, touchIDs, activeTouchCount in
                handleNativeTouchPhase(
                    phase: phase,
                    touchIDs: touchIDs,
                    activeTouchCount: activeTouchCount
                )
            }
        )
        .modifier(
            WidgetRepositionHoldModifier(
                action: repositionLongPressAction.map { activate in
                    {
                        // Invariant: the release that ends this hold must NOT
                        // toggle playback. The existing latch is the same one
                        // the scissors mode toggle uses, and the Button action
                        // clears it, so the very next tap works normally.
                        suppressReleaseTap = true
                        activate()
                    }
                }
            )
        )
        // A Button's internal tap recognizer can win over
        // `.onLongPressGesture` on a physical device. Keep Button semantics,
        // but recognize the hold alongside it so the scissors mode toggle
        // and frame-step fast scan both fire reliably.
        .simultaneousGesture(
            // Owner spec: the scissors MODE TOGGLE is a deliberate 0.5s hold;
            // only the frame-step fast scan uses the quicker 0.32s (review A4
            // caught ui17 flattening both to 0.32 — a hesitant 0.35s press
            // toggled the cut target instead of cutting).
            LongPressGesture(
                minimumDuration:
                    longPressToggle != nil ? 0.5 : 0.32,
                maximumDistance: 24
            )
                .onEnded { _ in
                    handleLongPress()
                },
            including: .all
        )
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .updating($isTouchGestureActive) { _, state, _ in
                    state = true
                }
                .onChanged { _ in
                    guard VideoTransportHoldLifecyclePolicy.acceptsContact(
                        isPressActive: pressLifecycleIsActive
                    ) else { return }
                    pressLifecycleIsActive = true
                    onContactBegan?()
                    // A cancelled hold can leave a latch with no Button
                    // release action to consume it. A new contact always
                    // starts a clean interaction.
                    suppressReleaseTap = false
                    let sequenceID = UUID().uuidString
                    activeTouchSequenceID = sequenceID
                    guard firesActionOnTouchDown, isEnabled else { return }

                    // IMPORTANT!! Timing alignment changes visible timeline
                    // truth. Dispatch it on the first touch sample so the
                    // subtitle surface can update while the finger is still
                    // down; touch-up must only finish the gesture.
                    suppressReleaseTap = true
                    let actionStartedAt = ProcessInfo.processInfo.systemUptime
                    action()
                    let actionElapsedMS = max(
                        0,
                        ProcessInfo.processInfo.systemUptime - actionStartedAt
                    ) * 1_000
                    AutomationLogger.shared.log(
                        "video_transport_touch_down_action",
                        fields: [
                            "touch_sequence_id": .string(sequenceID),
                            "control_id": .string(accessibilityID),
                            "phase": .string("action_completed"),
                            "activation_policy": .string("touch_down"),
                            "fires_on_touch_down": .bool(true),
                            "action_invoked_before_touch_up": .bool(true),
                            "dispatch_count": .int(1),
                            "action_elapsed_ms": .double(actionElapsedMS),
                            "frame_budget_ms": .double(
                                InteractionFrameBudgetPolicy.budgetMilliseconds()
                            ),
                            "status": .string("ok")
                        ]
                    )
                }
                .onEnded { _ in
                    if firesActionOnTouchDown,
                       let sequenceID = activeTouchSequenceID {
                        AutomationLogger.shared.log(
                            "video_transport_touch_down_action",
                            fields: [
                                "touch_sequence_id": .string(sequenceID),
                                "control_id": .string(accessibilityID),
                                "phase": .string("ended"),
                                "activation_policy": .string("touch_down"),
                                "dispatch_count": .int(1),
                                "status": .string("ok")
                            ]
                        )
                    }
                    activeTouchSequenceID = nil
                    pressLifecycleIsActive = false
                    repeatTask?.cancel()
                    repeatTask = nil
                },
            including: .all
        )
        .onChange(of: isTouchGestureActive) { _, isActive in
            guard !isActive else { return }
            // SwiftUI resets GestureState for both a normal end and a
            // cancellation, while DragGesture.onEnded is skipped on cancel.
            // The repeat task must therefore be stopped from this reset path.
            activeTouchSequenceID = nil
            pressLifecycleIsActive = false
            nativeTouchIDs.removeAll()
            repeatTask?.cancel()
            repeatTask = nil
        }
        .onDisappear {
            activeTouchSequenceID = nil
            pressLifecycleIsActive = false
            nativeTouchIDs.removeAll()
            repeatTask?.cancel()
            repeatTask = nil
        }
        .onChange(of: isEnabled) { _, _ in
            activeTouchSequenceID = nil
            pressLifecycleIsActive = false
            nativeTouchIDs.removeAll()
            repeatTask?.cancel()
            repeatTask = nil
        }
        .onChange(of: playbackState) { _, _ in
            activeTouchSequenceID = nil
            pressLifecycleIsActive = false
            nativeTouchIDs.removeAll()
            repeatTask?.cancel()
            repeatTask = nil
        }
        // Review A3: SwiftUI drops DragGesture.onEnded on touch CANCELLATION
        // (control center, incoming call) — the fast scan kept stepping and
        // the stale latch swallowed the next tap. App resign is the reliable
        // cancel signal available to a plain view.
        .onReceive(
            NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)
        ) { _ in
            activeTouchSequenceID = nil
            pressLifecycleIsActive = false
            suppressReleaseTap = false
            nativeTouchIDs.removeAll()
            repeatTask?.cancel()
            repeatTask = nil
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: .taptionPlaybackInteractionRequested
            )
        ) { _ in
            activeTouchSequenceID = nil
            pressLifecycleIsActive = false
            nativeTouchIDs.removeAll()
            repeatTask?.cancel()
            repeatTask = nil
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: .taptionVideoTransportMultitouchCancelled
            )
        ) { _ in
            nativeTouchIDs.removeAll()
            cancelRepeatForNativeTouch()
        }
        // A button with a mode toggle must never disable itself: the owner
        // hit a deadlock where switching the scissors to a mode with no
        // target at the playhead turned isEnabled false, which killed the
        // very long-press needed to switch back. Toggle-capable buttons keep
        // their gestures alive and gate only the tap action (above).
        .disabled(!isEnabled && longPressToggle == nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityIdentifier(accessibilityID)
    }

    private func handleLongPress() {
        if let longPressToggle {
            guard VideoTransportHoldLifecyclePolicy.canStartModeToggle(
                isPressActive: pressLifecycleIsActive,
                hasActivePressToken: activeTouchSequenceID != nil,
                hasSingleNativeTouch: nativeTouchIDs.count == 1
            ) else { return }
            activeTouchSequenceID = nil
            pressLifecycleIsActive = false
            repeatTask?.cancel()
            repeatTask = nil
            // Mode switching is always allowed — it is how the user escapes
            // a mode whose tap action currently has no target. The release
            // tap after this hold must not fire a cut; the latch is armed
            // here and cleared either by the swallowed release (Button
            // action) or on the next long-press cycle.
            suppressReleaseTap = true
            longPressToggle()
            return
        }
        guard isEnabled else { return }
        startFastScan()
    }


    private func startFastScan() {
        guard VideoTransportHoldLifecyclePolicy.canStartFastScan(
            isEnabled: isEnabled,
            hasLongPressAction: longPressAction != nil,
            isPressActive: pressLifecycleIsActive,
            hasActivePressToken: activeTouchSequenceID != nil,
            hasRepeatTask: repeatTask != nil,
            hasSingleNativeTouch: nativeTouchIDs.count == 1
        ), let longPressAction,
           let sequenceID = activeTouchSequenceID else { return }
        suppressReleaseTap = true
        repeatTask = Task { @MainActor in
            var repeatTick = 0
            while !Task.isCancelled,
                  VideoTransportHoldLifecyclePolicy.ownsPress(
                      activePressToken: activeTouchSequenceID,
                      candidatePressToken: sequenceID,
                      isPressActive: pressLifecycleIsActive
                  ) {
                longPressAction()
                let interval = VideoTransportHoldAccelerationPolicy
                    .repeatIntervalNanoseconds(repeatTick: repeatTick)
                repeatTick += 1
                do {
                    try await Task.sleep(nanoseconds: interval)
                } catch {
                    break
                }
            }
        }
    }

    private func handleNativeTouchPhase(
        phase: VideoTransportNativeTouchPhase,
        touchIDs: Set<ObjectIdentifier>,
        activeTouchCount: Int
    ) {
        switch phase {
        case .began:
            let currentTouchIDs = nativeTouchIDs
            nativeTouchIDs = VideoTransportNativeTouchLifecyclePolicy.activeTouchIDs(
                phase: phase,
                currentTouchIDs: currentTouchIDs,
                eventTouchIDs: touchIDs
            )
            if VideoTransportNativeTouchLifecyclePolicy.cancelsRepeat(
                phase: phase,
                currentTouchIDs: currentTouchIDs,
                eventTouchIDs: touchIDs,
                activeTouchCount: activeTouchCount
            ) {
                cancelRepeatForNativeTouch()
            }
        case .ended:
            let currentTouchIDs = nativeTouchIDs
            nativeTouchIDs = VideoTransportNativeTouchLifecyclePolicy.activeTouchIDs(
                phase: phase,
                currentTouchIDs: currentTouchIDs,
                eventTouchIDs: touchIDs
            )
            cancelRepeatForNativeTouch()
        case .cancelled, .multitouch:
            nativeTouchIDs = VideoTransportNativeTouchLifecyclePolicy.activeTouchIDs(
                phase: phase,
                currentTouchIDs: nativeTouchIDs,
                eventTouchIDs: touchIDs
            )
            if VideoTransportNativeTouchLifecyclePolicy.cancelsRepeat(
                phase: phase,
                currentTouchIDs: nativeTouchIDs,
                eventTouchIDs: touchIDs,
                activeTouchCount: activeTouchCount
            ) {
                cancelRepeatForNativeTouch()
            }
        }
    }

    private func cancelRepeatForNativeTouch() {
        activeTouchSequenceID = nil
        pressLifecycleIsActive = false
        repeatTask?.cancel()
        repeatTask = nil
    }

    private var resolvedAccentColor: Color? {
        if tintFollowsPlayheadSliceAction {
            return editorInterfaceSettings.palette.playbackSliceInk(
                for: editorInterfaceSettings.playheadSliceAction
            )
        }
        if let eraserTarget {
            return editorInterfaceSettings.palette.playbackEraseInk(for: eraserTarget)
        }
        return accentColor
    }

    private var iconColor: Color {
        // The filled accent play control needs the palette's on-accent ink for
        // a high-contrast glyph; disabled falls through to the standard path.
        if fillsAccentBackground, isEnabled {
            return filledAccentInkColor
                ?? editorInterfaceSettings.palette.playbackPlayInk
        }
        if showsAccent, let accentColor = resolvedAccentColor {
            if isEnabled {
                return accentColor
            }
            // The accent IS the mode indicator on toggle-capable buttons
            // (clip/subtitle use the theme's contrasting pair) and must survive
            // the disabled state — the long-press mode switch stays available
            // there. Plain accented buttons (clip skip) fall through to the
            // standard disabled color instead of a misleading dimmed accent.
            if longPressToggle != nil {
                return accentColor.opacity(0.45)
            }
        }
        if !showsAccent, let inactiveIconColor {
            return isEnabled
                ? inactiveIconColor
                : inactiveIconColor.opacity(0.38)
        }
        if editorInterfaceSettings.palette.usesLightControlAppearance {
            return isEnabled
                ? editorInterfaceSettings.palette.primaryText
                : editorInterfaceSettings.palette.mutedText.opacity(0.55)
        }
        return isEnabled ? Color.white : Color.white.opacity(0.38)
    }

    private var strokeColor: Color {
        if editorInterfaceSettings.palette.usesLightControlAppearance {
            return editorInterfaceSettings.palette.border.opacity(isEnabled ? 0.82 : 0.48)
        }
        return Color.white.opacity(isEnabled ? 0.16 : 0.08)
    }
}

private struct TransportEraserModeIcon: View {
    let target: TimelineSliceEditTarget
    let size: CGFloat

    var body: some View {
        ZStack {
            switch target {
            case .clip:
                TransportFilmCutTargetGlyph()
                    .frame(width: size * 0.96, height: size * 0.48)
                    .offset(x: size * 0.08, y: -size * 0.18)
            case .subtitle:
                Text(verbatim: "A")
                    .font(.system(size: size * 0.80, weight: .black, design: .rounded))
                    .offset(x: size * 0.12, y: -size * 0.13)
            }

            Image(systemName: "eraser")
                .font(.system(size: size * 0.54, weight: .bold))
                .rotationEffect(.degrees(-28))
                .offset(x: -size * 0.18, y: size * 0.24)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// PLAYRT1129: where the main transport's Play button is on screen while the
/// faster/slower buttons should show. Scales are relative to the button size,
/// so the overlay follows the transport's `scaleEffect`.
struct PlaybackRateControlAnchor: Equatable {
    let playButtonFrame: CGRect
    let isAbove: Bool
    let spacingScale: CGFloat
    let iconFontScale: CGFloat
    let buttonInsetScale: CGFloat
    let fastGuideVisible: Bool
}

struct PlaybackRateControlAnchorKey: PreferenceKey {
    static var defaultValue: PlaybackRateControlAnchor? = nil

    static func reduce(
        value: inout PlaybackRateControlAnchor?,
        nextValue: () -> PlaybackRateControlAnchor?
    ) {
        value = value ?? nextValue()
    }
}

/// PLAYRT1129: the icon-only faster (`hare.fill`) and slower (`tortoise.fill`)
/// buttons, stacked faster-over-slower on the transport's collision-safe side.
/// Drawn from the editor canvas root so nothing above the bottom-menu band
/// (trackpad, timeline) takes their touches.
struct PlaybackRateControlsOverlay: View {
    let anchor: PlaybackRateControlAnchor
    /// Global origin of the coordinate space this overlay is laid out in.
    let rootOrigin: CGPoint
    @ObservedObject private var rateStore = PlaybackRateStore.shared
    @ObservedObject private var knobModeStore = TimelinePlayheadKnobModeStore.shared
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    private var buttonSize: CGFloat { anchor.playButtonFrame.height }
    private var spacing: CGFloat { buttonSize * anchor.spacingScale }

    var body: some View {
        let frame = anchor.playButtonFrame
        VStack(spacing: spacing) {
            rateButton(.faster)
            rateButton(.slower)
        }
        .padding(PlaybackRateButtonLayoutPolicy.stackPadding)
        .background(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
            .fill(editorInterfaceSettings.palette.controlIslandBackground)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("group.video.rate")
        .position(
            x: frame.midX - rootOrigin.x,
            y: PlaybackRateButtonLayoutPolicy.stackCenterY(
                playButtonMinY: frame.minY,
                playButtonMaxY: frame.maxY,
                isAbove: anchor.isAbove,
                buttonSize: buttonSize,
                spacing: spacing,
                buttonInset: buttonSize * anchor.buttonInsetScale,
                fastGuideVisible: anchor.fastGuideVisible
            ) - rootOrigin.y
        )
    }

    private func rateButton(_ direction: PlaybackRateDirection) -> some View {
        let isFaster = direction == .faster
        return VideoTransportButton(
            title: appUILocalization.text(
                isFaster ? AppUIStrings.playbackRateFasterTitle : AppUIStrings.playbackRateSlowerTitle
            ),
            symbolName: isFaster ? "hare.fill" : "tortoise.fill",
            accessibilityID: isFaster ? "button.video.rate.faster" : "button.video.rate.slower",
            isEnabled: true,
            accentColor: editorInterfaceSettings.palette.playbackSearchModeAccent(
                knobModeStore.playbackSearchMode
            ),
            filledAccentInkColor: editorInterfaceSettings.palette.playbackStopInk,
            showsAccent: true,
            fillsAccentBackground: rateStore.direction == direction,
            size: buttonSize,
            iconFontSize: buttonSize * anchor.iconFontScale,
            iconScale: 0.62,
            action: { rateStore.tap(direction) }
        )
    }
}
