import SwiftUI

nonisolated enum SubtitleSoftwareKeyboardToolbarLayout {
    static let buttonSize: CGFloat = 44
    static let spacing: CGFloat = 6
    static let padding: CGFloat = 6
    static let size = CGSize(width: buttonSize * 5 + spacing * 4 + padding * 2,
                             height: buttonSize + padding * 2)

    static func isVisible(
        isEditing: Bool,
        keyboardHeight: CGFloat,
        hardwareKeyboardActive: Bool,
        isBlocked: Bool
    ) -> Bool {
        isEditing && !isBlocked && EditorKeyboardLayoutPolicy.isSoftwareKeyboardPresented(
            measuredHeight: keyboardHeight,
            isHardwareKeyboardActive: hardwareKeyboardActive
        )
    }

    /// Transport preferences are global; the overlay uses canvas coordinates.
    /// Keep the row inside the canvas and above the transport's touch targets.
    static func frame(
        transport: CGRect,
        container: CGRect,
        compactPreview: CGRect? = nil
    ) -> CGRect? {
        guard !transport.isEmpty, !transport.isInfinite, !transport.isNull,
              container.width >= size.width + padding * 2,
              container.intersects(transport) else { return nil }
        // A narrow phone has its subtitle editor immediately above playback.
        // Use the preview's interior there, leaving its top/bottom controls
        // and the subtitle text unobstructed. Preview coordinates are local.
        if let compactPreview {
            let interior = compactPreview.insetBy(dx: padding, dy: buttonSize + spacing)
            guard interior.width >= size.width, interior.height >= size.height else { return nil }
            return CGRect(x: interior.midX - size.width / 2,
                          y: interior.midY - size.height / 2,
                          width: size.width, height: size.height)
        }
        let y = transport.minY - container.minY - spacing - size.height
        guard y >= 0, y + size.height <= container.height else { return nil }
        let x = min(
            max(padding, transport.midX - container.minX - size.width / 2),
            container.width - padding - size.width
        )
        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }
}

extension SubtitleSoftwareKeyboardAction {
    var systemImage: String {
        switch self {
        case .backspace: "delete.left"
        case .cursorLeft: "arrow.left"
        case .lineBreak: "arrow.turn.down.left"
        case .cursorRight: "arrow.right"
        case .space: "space"
        }
    }

    var localizationKey: String {
        switch self {
        case .backspace: "editor.keyboard.backspace"
        case .cursorLeft: "keyboardNavigationLeftTitle"
        case .lineBreak: "editor.keyboard.line_break"
        case .cursorRight: "keyboardNavigationRightTitle"
        case .space: "editor.keyboard.space"
        }
    }

    var accessibilityID: String { "button.subtitle_keyboard.\(rawValue)" }
}

struct SubtitleSoftwareKeyboardToolbar: View {
    @Environment(\.editorInterfaceSettings) private var settings
    @Environment(\.appUILocalization) private var localization
    let enabled: Bool
    var isLifted = false
    let onPressBegan: () -> Void
    let onPressEnded: () -> Void
    let onAction: (SubtitleSoftwareKeyboardAction) -> Void
    /// KBF1127A01: a one-second hold on any button lifts the floating toolbar.
    var onLift: (() -> Void)? = nil
    /// Present only while the toolbar rests away from home.
    var onResetPlacement: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: SubtitleSoftwareKeyboardToolbarLayout.spacing) {
            ForEach(SubtitleSoftwareKeyboardAction.allCases, id: \.self) { action in
                SpecialTouchAreaKeyboardPreservingButton(
                    enabled: enabled,
                    preservesKeyboardOnTouch: true,
                    endsPreservationOnTouchUp: true,
                    firesActionOnTouchDown: false,
                    editorInterfaceSettings: settings,
                    accentColor: settings.palette.controlAccentA,
                    iconColorOverride: nil,
                    backgroundFill: settings.palette.controlIslandBackground,
                    accessibilityID: action.accessibilityID,
                    accessibilityLabel: localization.text(key: action.localizationKey, source: ""),
                    diagnosticsAction: "subtitle_keyboard_\(action.rawValue)",
                    onPressBegan: onPressBegan,
                    onPressEnded: onPressEnded,
                    repositionLongPressAction: onLift,
                    action: { onAction(action) }
                ) {
                    Image(systemName: action.systemImage)
                        .font(.system(size: 20, weight: .semibold))
                }
                .frame(width: SubtitleSoftwareKeyboardToolbarLayout.buttonSize,
                       height: SubtitleSoftwareKeyboardToolbarLayout.buttonSize)
                .accessibilityHint(onLift == nil ? "" : localization.text(
                    key: "editor.keyboard.toolbar.move_hint", source: ""
                ))
                .accessibilityActions {
                    if let onResetPlacement {
                        Button(localization.text(key: "editor.keyboard.toolbar.reset_position", source: ""),
                               action: onResetPlacement)
                    }
                }
            }
        }
        .padding(SubtitleSoftwareKeyboardToolbarLayout.padding)
        .background(VideoSurfaceControlExclusion())
        .background(settings.palette.controlIslandBackground,
                    in: RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius)
                .stroke(isLifted ? settings.palette.controlAccentA : settings.palette.controlIslandDivider,
                        lineWidth: isLifted ? 2 : 1)
                .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(isLifted ? 0.35 : 0), radius: 10, y: 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("toolbar.subtitle_software_keyboard")
    }
}

extension EditorCanvasView {
    @ViewBuilder
    func softwareKeyboardEditingToolbar(
        transportFrames: [CGRect],
        containerFrame: CGRect,
        compactPreview: CGRect?
    ) -> some View {
        if SubtitleSoftwareKeyboardToolbarLayout.isVisible(
            isEditing: editorMode.activeEditingSession != nil,
            keyboardHeight: layoutKeyboardHeight,
            hardwareKeyboardActive: isHardwareKeyboardActiveForInputRouting,
            isBlocked: isHomeScreen || isDocumentEditingBlocked || isAppModalInputBlocked
        ), let session = editorMode.activeEditingSession,
           let frame = transportFrames.compactMap({
               SubtitleSoftwareKeyboardToolbarLayout.frame(
                   transport: $0, container: containerFrame, compactPreview: compactPreview
               )
           }).first {
            // KBF1127A01: the toolbar floats in a window above the software
            // keyboard; `frame` stays its home (snap target).
            SubtitleKeyboardToolbarOverlayHost(
                home: frame.offsetBy(dx: containerFrame.minX, dy: containerFrame.minY),
                enabled: !isPlaying && pendingSubtitleSplitDraft == nil
                    && textInputNavigationController.activeSegmentID == session.targetSegmentID
                    && textInputNavigationController.activeTextViewIsFirstResponderForDiagnostics,
                settings: effectiveEditorInterfaceSettings,
                localization: appUILocalization,
                onPressBegan: beginKeyboardNavigationInteraction,
                onPressEnded: endKeyboardNavigationInteraction,
                onAction: { action in
                    guard !isDocumentEditingBlocked, !isPlaying,
                          pendingSubtitleSplitDraft == nil else { return }
                    HelpPracticeSignalLedger.shared.recordSoftwareKeyboardToolbarAction()
                    textInputNavigationController.performSoftwareKeyboardAction(
                        action, for: session.targetSegmentID
                    )
                }
            )
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
        }
    }
}
