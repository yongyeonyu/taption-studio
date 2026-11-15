import SwiftUI
import Combine
import TaptionCoreEngine

nonisolated enum TrackpadSpecialTouchAreaStyle {
    /// Owner: the special touch widget reads as a rounded card.
    static let cardCornerRadius: CGFloat = 12
    static let enlargedGlyphScale: CGFloat = 1.1

    static func visualScale(for action: TouchWidgetTrackpadControlAction) -> CGFloat {
        switch action {
        case .playback, .repeatPlayback, .tabTiming, .speakerAvatarExpression:
            return enlargedGlyphScale
        case .previous, .next, .cursorLeft, .cursorRight, .backspace, .space,
             .restart, .recordToggle:
            return 1
        }
    }
}

struct SegmentToolButtonStyle: ButtonStyle {
    let editorInterfaceSettings: EditorInterfaceSettings
    let accentColor: Color
    let borderColor: Color?
    let size: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        let isPressed = configuration.isPressed
        let resolvedBorderColor = borderColor
            ?? editorInterfaceSettings.palette.controlIslandSubtleStroke
        configuration.label
            .foregroundStyle(accentColor.opacity(editorInterfaceSettings.palette.usesLightControlAppearance ? 0.88 : 0.96))
            .frame(width: size, height: size)
            .background(
                isPressed
                    ? editorInterfaceSettings.palette.controlIslandSelectedFill
                    : editorInterfaceSettings.palette.controlIslandSubtleFill
            )
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
                    .stroke(
                        isPressed
                            ? editorInterfaceSettings.palette.controlAccentA
                            : resolvedBorderColor,
                        lineWidth: isPressed ? 1.5 : 1
                    )
            )
            .shadow(
                color: isPressed
                    ? editorInterfaceSettings.palette.floatingCardShadow
                    : Color.clear,
                radius: isPressed ? TaptionDesignMetrics.cardShadowRadius : 0
            )
            .contentShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
            )
    }
}

struct SegmentToolButton: View {
    let systemName: String
    let accessibilityID: String
    let accessibilityLabel: String
    let iconAccentColor: Color?
    let borderAccentColor: Color?
    let size: CGFloat
    let iconSizeOverride: CGFloat?
    let fontWeightOverride: Font.Weight?
    /// Optional live value for a glyph button. The red zoom control uses
    /// this to expose its configured window duration without replacing the
    /// established icon/hit target.
    let statusText: String?
    let action: () -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    init(
        systemName: String,
        accessibilityID: String,
        accessibilityLabel: String,
        iconAccentColor: Color? = nil,
        borderAccentColor: Color? = nil,
        size: CGFloat = 28,
        iconSizeOverride: CGFloat? = nil,
        fontWeightOverride: Font.Weight? = nil,
        statusText: String? = nil,
        action: @escaping () -> Void
    ) {
        self.systemName = systemName
        self.accessibilityID = accessibilityID
        self.accessibilityLabel = accessibilityLabel
        self.iconAccentColor = iconAccentColor
        self.borderAccentColor = borderAccentColor
        self.size = size
        self.iconSizeOverride = iconSizeOverride
        self.fontWeightOverride = fontWeightOverride
        self.statusText = statusText
        self.action = action
    }

    private var defaultAccentColor: Color {
        if editorInterfaceSettings.palette.usesDarkControlAppearance {
            return editorInterfaceSettings.palette.controlIslandPrimaryText
        }
        return editorInterfaceSettings.palette.usesLightControlAppearance
            ? editorInterfaceSettings.palette.controlAccentA
            : editorInterfaceSettings.palette.controlAccentB
    }

    private var resolvedAccentColor: Color {
        iconAccentColor ?? defaultAccentColor
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                Image(systemName: systemName)
                    .font(.system(size: iconSizeOverride ?? (size * (15.0 / 28.0)), weight: fontWeightOverride ?? .medium))
                    .offset(y: statusText == nil ? 0 : -size * 0.13)

                if let statusText {
                    Text(statusText)
                        .font(.system(size: max(6, size * 0.24), weight: .bold, design: .monospaced))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .offset(y: size * 0.25)
                }
            }
        }
        .buttonStyle(SegmentToolButtonStyle(
            editorInterfaceSettings: editorInterfaceSettings,
            accentColor: resolvedAccentColor,
            borderColor: borderAccentColor,
            size: size
        ))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(appUILocalization.text(accessibilityLabel))
        .accessibilityValue(statusText ?? "")
        .accessibilityIdentifier(accessibilityID)
    }
}

struct SegmentTextToolButton: View {
    let title: String
    let accessibilityID: String
    let accessibilityLabel: String
    let accentColor: Color
    let borderColor: Color
    let size: CGFloat
    let fontSize: CGFloat
    let action: () -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    init(
        title: String,
        accessibilityID: String,
        accessibilityLabel: String,
        accentColor: Color,
        borderColor: Color,
        size: CGFloat,
        fontSize: CGFloat,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.accessibilityID = accessibilityID
        self.accessibilityLabel = accessibilityLabel
        self.accentColor = accentColor
        self.borderColor = borderColor
        self.size = size
        self.fontSize = fontSize
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                Text(title)
                    .font(.system(size: fontSize, weight: .bold, design: .monospaced))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .buttonStyle(SegmentToolButtonStyle(
            editorInterfaceSettings: editorInterfaceSettings,
            accentColor: accentColor,
            borderColor: borderColor,
            size: size
        ))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(appUILocalization.text(accessibilityLabel))
        .accessibilityValue(title)
        .accessibilityIdentifier(accessibilityID)
    }
}

nonisolated struct TrackpadSpeakerAvatarTarget: Sendable {
    let segment: SubtitleSegment
    let lineIndex: Int
    let speakerSlotIndex: Int
    let character: SpeakerAvatarCharacterReference
    let settings: SubtitleStyleSettings

    var representativeToken: String {
        SpeakerAvatarFrameToken.make(
            character: character,
            selection: SpeakerAvatarTileSelection(pack: .talking, tile: 1)
        )
    }

    var hasExpressions: Bool {
        SpeakerAvatarPackCapabilityRegistry.shared
            .capabilities(for: character)
            .hasExpressions
    }

    var presentationID: TrackpadSpeakerAvatarPresentationID {
        let borderStyle = settings.speakerAvatarBorderStyle(
            for: speakerSlotIndex
        )
        return TrackpadSpeakerAvatarPresentationID(
            segmentID: segment.id,
            lineIndex: lineIndex,
            speakerSlotIndex: speakerSlotIndex,
            character: character,
            cropMode: settings.speakerAvatarProjectConfiguration.shape.cropMode.rawValue,
            speakerColorHex: settings.speakerColorHex(for: speakerSlotIndex),
            backgroundColorHex: settings.speakerAvatarBackgroundColorHex(
                for: speakerSlotIndex
            ),
            borderLineStyle: borderStyle.lineStyle.rawValue,
            borderWidth: borderStyle.width,
            borderColorHex: settings.speakerAvatarBorderColorHex(
                for: speakerSlotIndex
            ),
            squareCornerRadius: settings.backgroundCornerRadius
        )
    }
}

nonisolated struct TrackpadSpeakerAvatarPresentationID: Hashable, Sendable {
    let segmentID: UUID
    let lineIndex: Int
    let speakerSlotIndex: Int
    let character: SpeakerAvatarCharacterReference
    let cropMode: String
    let speakerColorHex: String
    let backgroundColorHex: String
    let borderLineStyle: String
    let borderWidth: Int
    let borderColorHex: String
    let squareCornerRadius: Int
}

nonisolated enum TrackpadSpeakerAvatarTargetResolver {
    static func resolve(
        subtitles: [SubtitleSegment],
        selectedSubtitleID: UUID?,
        activeSubtitleID: UUID? = nil,
        settings: SubtitleStyleSettings
    ) -> TrackpadSpeakerAvatarTarget? {
        let activeSegment = activeSubtitleID.flatMap { activeID in
            subtitles.first(where: { $0.id == activeID && !$0.isGap })
        }
        let selectedSegment = selectedSubtitleID.flatMap { selectedID in
            subtitles.first(where: { $0.id == selectedID && !$0.isGap })
        }
        guard let segment = activeSegment ?? selectedSegment else { return nil }
        let normalizedSettings = settings.normalized
        let displayLines = SubtitleLineDisplayPolicy.displayLines(for: segment.text)
        let lineCount = max(1, displayLines.count)
        let assignments = segment.resolvedSpeakerLineAssignments(lineCount: lineCount)
        for lineIndex in assignments.indices {
            guard let slotIndex = SubtitleStyleSettings.slotIndex(
                forSpeakerID: assignments[lineIndex]
            ) else { continue }
            let behavior = normalizedSettings.speakerAvatarBehavior(for: slotIndex)
            guard let character = behavior.character else { continue }
            return TrackpadSpeakerAvatarTarget(
                segment: segment,
                lineIndex: lineIndex,
                speakerSlotIndex: slotIndex,
                character: character,
                settings: normalizedSettings
            )
        }
        return nil
    }
}

struct TrackpadSpecialTouchAreaView: View {
    let isVideoLoaded: Bool
    let isPlaying: Bool
    let isSelectedSubtitleLoopPlaybackActive: Bool
    let mode: TrackpadSpecialTouchMode
    let showsRecordPremiumBadge: Bool
    let isEnabled: Bool
    let isEditingText: Bool
    var subtitleMoveModeActions: SubtitleMoveModeActionSet? = nil
    @ObservedObject var subtitleMoveModeCoordinator: SubtitleMoveModeCoordinator
    let onTogglePlayback: () -> Void
    let onToggleSelectedSubtitleLoopPlayback: () -> Void
    let onTabTiming: () -> Void
    let onScriptPrevious: () -> Void
    let onScriptNext: () -> Void
    let onCursorLeft: () -> Void
    let onCursorRight: () -> Void
    let onBackspace: () -> Void
    let onInsertSpace: () -> Void
    let onEditingNavigationTouchBegan: () -> Void
    let onEditingNavigationTouchEnded: () -> Void
    let onScriptRestart: () -> Void
    let onScriptRecordToggle: () -> Void
    var speakerAvatarTarget: TrackpadSpeakerAvatarTarget? = nil
    var onChooseSpeakerAvatarExpression: (
        SpeakerAvatarEditChoice,
        SpeakerAvatarEditScope
    ) -> Void = { _, _ in }
    /// Owner 07-29: a 1s hold on THIS area's play button arms reposition mode for
    /// the whole control column (zoom toolbar + special buttons, which already
    /// share one `controlColumnFrame` and already flip sides together). `nil`
    /// disables the feature for this instance.
    var onEnterControlColumnReposition: (() -> Void)? = nil
    var isClipReorderModeActive = false
    var canBeginClipReorderMode = false
    var onBeginClipReorderMode: () -> Void = {}
    var canEditSelectedClipTransition = false
    var onEditSelectedClipTransition: () -> Void = {}
    var canUndo = false
    var undoCount = 0
    var onUndo: () -> Void = {}
    var canRedo = false
    var onRedo: () -> Void = {}
    /// IPHNUX1107 (owner 2026-11-08): iPhone undo/redo live in the top bar, so
    /// the iPhone key column drops its history row. iPad keeps it.
    var showsHistoryRow = true
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var isSpeakerAvatarExpressionPickerPresented = false

    private var accentColor: Color {
        editorInterfaceSettings.palette.controlAccentB
    }

    private var specialBackgroundFill: Color {
        // Owner: card styling — neutral toolbar tone instead of the recessed
        // near-black well, with rounded corners (below).
        editorInterfaceSettings.palette.controlIslandBackground
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: TrackpadSpecialTouchAreaStyle.cardCornerRadius, style: .continuous)
                .fill(specialBackgroundFill)

            switch mode {
            case .playback:
                specialGrid(isRecording: false)

            case let .script(isRecording):
                specialGrid(isRecording: isRecording)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: TrackpadSpecialTouchAreaStyle.cardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: TrackpadSpecialTouchAreaStyle.cardCornerRadius, style: .continuous)
                .stroke(
                    editorInterfaceSettings.palette.controlIslandDivider.opacity(
                        TimelineTrackpadSurfaceLayout.specialAreaStrokeOpacity
                    ),
                    lineWidth: 1
                )
        )
        .overlay {
            EmptyView()
        }
        .taptionPopupMenu(
            title: appUILocalization.text(AppUIStrings.speakerAvatarSpecialExpressionButtonTitle),
            systemImage: "face.smiling",
            isPresented: $isSpeakerAvatarExpressionPickerPresented,
            identifier: "speaker_avatar.expression_menu",
            cardWidth: 496
        ) {
            if let speakerAvatarTarget, speakerAvatarTarget.hasExpressions {
                SpeakerAvatarQuickPickerView(
                    segment: speakerAvatarTarget.segment,
                    lineIndex: speakerAvatarTarget.lineIndex,
                    settings: speakerAvatarTarget.settings,
                    expressionOnly: true
                ) { choice, scope in
                    onChooseSpeakerAvatarExpression(choice, scope)
                    isSpeakerAvatarExpressionPickerPresented = false
                }
                .id(speakerAvatarTarget.presentationID)
            }
        }
        .onChange(of: speakerAvatarTarget?.segment.id) { previousID, selectedID in
            if previousID != selectedID {
                isSpeakerAvatarExpressionPickerPresented = false
            }
        }
        .onDisappear {
            subtitleMoveModeCoordinator.cancel()
        }
        .onReceive(
            NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)
        ) { _ in
            subtitleMoveModeCoordinator.cancel()
        }
        .onChange(of: isEditingText) { _, isEditing in
            if isEditing {
                subtitleMoveModeCoordinator.cancel()
            }
        }
        .onChange(of: isEnabled) { _, enabled in
            if !enabled {
                subtitleMoveModeCoordinator.cancel()
            }
        }
    }

    @ViewBuilder
    private func specialGrid(isRecording: Bool) -> some View {
        let rows = scriptKeyRows(isRecording: isRecording)
        GeometryReader { proxy in
            let rowCount = max(rows.count + (showsHistoryRow ? 2 : 1), 1)
            let rowHeight = proxy.size.height / CGFloat(rowCount)
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    let columnCount = max(row.count, 1)
                    let columnWidth = proxy.size.width / CGFloat(columnCount)
                    HStack(spacing: 0) {
                        ForEach(row) { descriptor in
                            scriptButton(
                                descriptor: descriptor,
                                enabled: isEnabled && !isClipReorderModeActive
                            )
                                .frame(width: columnWidth, height: rowHeight)
                        }
                    }
                    .frame(height: rowHeight)
                }
                clipReorderControlRow(rowHeight: rowHeight)
                if showsHistoryRow {
                    historyControlRow(rowHeight: rowHeight)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
    }

    private func historyControlRow(rowHeight: CGFloat) -> some View {
        HStack(spacing: 0) {
            historyControlButton(
                systemName: "arrow.uturn.backward",
                enabled: isEnabled && canUndo && !isClipReorderModeActive,
                badgeCount: undoCount,
                accessibilityID: "button.trackpad.history.undo",
                accessibilityLabel: appUILocalization.text("Undo"),
                diagnosticsAction: "history_undo",
                action: onUndo
            )
            .helpCoreTutorialAnchor(.specialUndo)
            historyControlButton(
                systemName: "arrow.uturn.forward",
                enabled: isEnabled && canRedo && !isClipReorderModeActive,
                badgeCount: 0,
                accessibilityID: "button.trackpad.history.redo",
                accessibilityLabel: appUILocalization.text("Redo"),
                diagnosticsAction: "history_redo",
                action: onRedo
            )
            .helpCoreTutorialAnchor(.specialRedo)
        }
        .frame(height: rowHeight)
    }

    private func historyControlButton(
        systemName: String,
        enabled: Bool,
        badgeCount: Int,
        accessibilityID: String,
        accessibilityLabel: String,
        diagnosticsAction: String,
        action: @escaping () -> Void
    ) -> some View {
        SpecialTouchAreaKeyboardPreservingButton(
            enabled: enabled,
            preservesKeyboardOnTouch: false,
            endsPreservationOnTouchUp: true,
            firesActionOnTouchDown: false,
            editorInterfaceSettings: editorInterfaceSettings,
            accentColor: accentColor,
            iconColorOverride: nil,
            backgroundFill: specialBackgroundFill,
            accessibilityID: accessibilityID,
            accessibilityLabel: accessibilityLabel,
            accessibilityValue: badgeCount > 0
                ? appUILocalization.text(
                    AppUIStrings.undoAvailableCountAccessibilityValue,
                    replacements: ["{count}": String(badgeCount)]
                )
                : nil,
            diagnosticsAction: diagnosticsAction,
            onPressBegan: {},
            onPressEnded: {},
            action: action
        ) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: systemName)
                    .font(.system(size: 16, weight: .bold))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                if badgeCount > 0 {
                    Text(badgeCount > 99 ? "99+" : String(badgeCount))
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .padding(.horizontal, 4)
                        .frame(minWidth: 16, minHeight: 16)
                        .background(
                            Capsule(style: .continuous)
                                .fill(editorInterfaceSettings.palette.destructiveAccent)
                        )
                        .padding(4)
                }
            }
        }
    }

    private func clipReorderControlRow(rowHeight: CGFloat) -> some View {
        HStack(spacing: 0) {
            clipReorderControlButton(
                enabled: isEnabled
                    && canBeginClipReorderMode
                    && !isClipReorderModeActive,
                accessibilityID: "button.trackpad.clip_reorder.begin",
                accessibilityLabel: AppUIStrings.clipReorderModeButtonTitle,
                diagnosticsAction: "clip_reorder_begin",
                action: onBeginClipReorderMode
            ) {
                clipEditModeGlyph
            }
            .helpCoreTutorialAnchor(.specialClipReorder)
            clipReorderControlButton(
                enabled: isEnabled
                    && canEditSelectedClipTransition
                    && !isClipReorderModeActive,
                accessibilityID: "button.trackpad.clip_transition.edit",
                accessibilityLabel: AppUIStrings.clipTransitionSpecialButtonTitle,
                diagnosticsAction: "clip_transition_edit",
                action: onEditSelectedClipTransition
            ) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 16, weight: .bold))
            }
            .helpCoreTutorialAnchor(.specialClipTransition)
        }
        .frame(height: rowHeight)
    }

    private var clipEditModeGlyph: some View {
        ZStack(alignment: .bottomTrailing) {
            Image(systemName: "film")
                .font(.system(size: 16, weight: .bold))
                .frame(width: 18, height: 18)
            Image(systemName: "pencil")
                .font(.system(size: 7, weight: .black))
                .offset(x: 2, y: 2)
        }
        .frame(width: 20, height: 20)
    }

    private func clipReorderControlButton<Icon: View>(
        enabled: Bool,
        accessibilityID: String,
        accessibilityLabel: String,
        diagnosticsAction: String,
        action: @escaping () -> Void,
        @ViewBuilder icon: @escaping () -> Icon
    ) -> some View {
        SpecialTouchAreaKeyboardPreservingButton(
            enabled: enabled,
            preservesKeyboardOnTouch: false,
            endsPreservationOnTouchUp: true,
            firesActionOnTouchDown: false,
            editorInterfaceSettings: editorInterfaceSettings,
            accentColor: accentColor,
            iconColorOverride: nil,
            backgroundFill: specialBackgroundFill,
            accessibilityID: accessibilityID,
            accessibilityLabel: appUILocalization.text(accessibilityLabel),
            diagnosticsAction: diagnosticsAction,
            onPressBegan: {},
            onPressEnded: {},
            action: action
        ) {
            icon()
        }
    }

    private func scriptKeyRows(isRecording: Bool) -> [[TrackpadScriptKeyDescriptor]] {
        if isEditingText {
            return [
                [
                    TrackpadScriptKeyDescriptor(
                        id: "backspace",
                        systemName: "delete.backward",
                        accessibilityID: "button.trackpad.special.backspace",
                        accessibilityLabel: "Backspace",
                        action: .backspace
                    ),
                    TrackpadScriptKeyDescriptor(
                        id: "space",
                        text: "ㄷ",
                        accessibilityID: "button.trackpad.special.space",
                        accessibilityLabel: "Space",
                        action: .space
                    )
                ],
                [
                    TrackpadScriptKeyDescriptor(
                        id: "cursor_left",
                        text: "<-",
                        accessibilityID: "button.trackpad.special.cursor_left",
                        accessibilityLabel: AppUIStrings.keyboardNavigationLeftTitle,
                        action: .cursorLeft
                    ),
                    TrackpadScriptKeyDescriptor(
                        id: "cursor_right",
                        text: "->",
                        accessibilityID: "button.trackpad.special.cursor_right",
                        accessibilityLabel: AppUIStrings.keyboardNavigationRightTitle,
                        action: .cursorRight
                    )
                ],
                supplementalKeyRow
            ]
        }

        var rows = [
            [
                TrackpadScriptKeyDescriptor(
                    id: "previous",
                    text: "<<",
                    accessibilityID: "button.trackpad.special.previous",
                    accessibilityLabel: AppUIStrings.timelineTrackpadSpecialScriptPreviousTitle,
                    action: .previous
                ),
                TrackpadScriptKeyDescriptor(
                    id: "next",
                    text: ">>",
                    accessibilityID: "button.trackpad.special.next",
                    accessibilityLabel: AppUIStrings.timelineTrackpadSpecialScriptNextTitle,
                    action: .next
                )
            ],
            [
                TrackpadScriptKeyDescriptor(
                    id: "playback",
                    systemName: isPlaying ? "pause.fill" : "play.fill",
                    accessibilityID: "button.trackpad.special.playback",
                    accessibilityLabel: AppUIStrings.timelineTrackpadSpecialPlaybackTitle,
                    action: .playback
                ),
                TrackpadScriptKeyDescriptor(
                    id: "repeat",
                    systemName: isSelectedSubtitleLoopPlaybackActive ? "repeat.circle.fill" : "repeat",
                    accessibilityID: "button.trackpad.special.repeat",
                    accessibilityLabel: AppUIStrings.timelineTrackpadSpecialRepeatTitle,
                    action: .repeatPlayback
                )
            ]
        ]
        if case .script = mode {
            rows.append([
                TrackpadScriptKeyDescriptor(
                    id: "record",
                    systemName: isRecording ? "stop.fill" : "record.circle",
                    accessibilityID: "button.trackpad.special.record",
                    accessibilityLabel: isRecording
                        ? AppUIStrings.timelineTrackpadSpecialScriptStopTitle
                        : AppUIStrings.timelineTrackpadSpecialScriptRecordTitle,
                    action: .recordToggle
                ),
                TrackpadScriptKeyDescriptor(
                    id: "restart",
                    systemName: "arrow.counterclockwise",
                    accessibilityID: "button.trackpad.special.restart",
                    accessibilityLabel: AppUIStrings.timelineTrackpadSpecialScriptRestartTitle,
                    action: .restart
                )
            ])
        }
        rows.append(supplementalKeyRow)
        return rows
    }

    private var supplementalKeyRow: [TrackpadScriptKeyDescriptor] {
        [
            TrackpadScriptKeyDescriptor(
                id: "marker_memo",
                systemName: TimelineMarker.iconSystemName,
                accessibilityID: "button.trackpad.special.marker_memo",
                accessibilityLabel: AppUIStrings.timelineTrackpadSpecialMarkerMemoTitle,
                action: .tabTiming
            ),
            TrackpadScriptKeyDescriptor(
                id: "speaker_avatar_expression",
                systemName: "face.smiling",
                accessibilityID: "button.trackpad.special.speaker_avatar_expression",
                accessibilityLabel: AppUIStrings.speakerAvatarSpecialExpressionButtonTitle,
                action: .speakerAvatarExpression
            )
        ]
    }
}

struct TrackpadFloatingTextNavigationWidgetView: View {
    let sideLength: CGFloat
    let onBackspace: () -> Void
    let onInsertSpace: () -> Void
    let onCursorLeft: () -> Void
    let onCursorRight: () -> Void
    let onTouchBegan: () -> Void
    let onTouchEnded: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    private var accentColor: Color {
        editorInterfaceSettings.palette.controlAccentB
    }

    private var backgroundFill: Color {
        editorInterfaceSettings.palette.controlIslandBackground
    }

    private var buttonFontSize: CGFloat {
        max(13, min(18, sideLength * 0.17))
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: TrackpadSpecialTouchAreaStyle.cardCornerRadius, style: .continuous)
                .fill(backgroundFill)

            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    navigationButton(
                        title: "⌫",
                        accessibilityID: "button.trackpad.special.backspace",
                        accessibilityLabel: "Backspace",
                        diagnosticsAction: "backspace",
                        firesActionOnTouchDown: false,
                        action: onBackspace
                    )
                    navigationButton(
                        title: "⊔",
                        accessibilityID: "button.trackpad.special.space",
                        accessibilityLabel: "Space",
                        diagnosticsAction: "space",
                        firesActionOnTouchDown: false,
                        action: onInsertSpace
                    )
                }

                HStack(spacing: 0) {
                    navigationButton(
                        title: "<-",
                        accessibilityID: "button.trackpad.special.cursor_left",
                        accessibilityLabel: AppUIStrings.keyboardNavigationLeftTitle,
                        diagnosticsAction: "cursor_left",
                        firesActionOnTouchDown: false,
                        action: onCursorLeft
                    )
                    navigationButton(
                        title: "->",
                        accessibilityID: "button.trackpad.special.cursor_right",
                        accessibilityLabel: AppUIStrings.keyboardNavigationRightTitle,
                        diagnosticsAction: "cursor_right",
                        firesActionOnTouchDown: false,
                        action: onCursorRight
                    )
                }
            }
        }
        .frame(width: sideLength, height: sideLength)
        .clipShape(RoundedRectangle(cornerRadius: TrackpadSpecialTouchAreaStyle.cardCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: TrackpadSpecialTouchAreaStyle.cardCornerRadius, style: .continuous)
                .stroke(
                    editorInterfaceSettings.palette.controlIslandDivider.opacity(
                        TimelineTrackpadSurfaceLayout.specialAreaStrokeOpacity
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: Color.black.opacity(0.22), radius: 6, y: 2)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("widget.trackpad.floating_text_navigation")
    }

    private func navigationButton(
        title: String,
        accessibilityID: String,
        accessibilityLabel: String,
        diagnosticsAction: String,
        firesActionOnTouchDown: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let _ = logKeyboardLifecycleFunction()
        return SpecialTouchAreaKeyboardPreservingButton(
            enabled: true,
            preservesKeyboardOnTouch: true,
            endsPreservationOnTouchUp: !firesActionOnTouchDown,
            firesActionOnTouchDown: firesActionOnTouchDown,
            editorInterfaceSettings: editorInterfaceSettings,
            accentColor: accentColor,
            iconColorOverride: nil,
            backgroundFill: backgroundFill,
            accessibilityID: accessibilityID,
            accessibilityLabel: accessibilityLabel,
            diagnosticsAction: diagnosticsAction,
            onPressBegan: onTouchBegan,
            onPressEnded: onTouchEnded,
            action: action
        ) {
            Text(title)
                .font(.system(size: buttonFontSize, weight: .black, design: .monospaced))
        }
    }
}

struct SpecialTouchAreaKeyboardPreservingButton<Label: View>: View {
    let enabled: Bool
    let preservesKeyboardOnTouch: Bool
    let endsPreservationOnTouchUp: Bool
    let firesActionOnTouchDown: Bool
    let editorInterfaceSettings: EditorInterfaceSettings
    let accentColor: Color
    let iconColorOverride: Color?
    let backgroundFill: Color
    let accessibilityID: String
    let accessibilityLabel: String
    var accessibilityValue: String? = nil
    let diagnosticsAction: String
    let onPressBegan: () -> Void
    let onPressEnded: () -> Void
    var subtitleMoveDirection: SubtitleTransportMoveDirection? = nil
    var subtitleMoveModeIsActive = false
    var onSubtitleMovePressBegan:
        ((SubtitleTransportMoveDirection, SubtitleMoveModePressID) -> Void)? = nil
    var onSubtitleMovePressEnded:
        ((SubtitleTransportMoveDirection, SubtitleMoveModePressID) -> Bool)? = nil
    var onSubtitleMoveCancel: (() -> Void)? = nil
    /// Owner 07-29: a 1s hold on the special area's PLAY button arms control
    /// column reposition mode. Only that one descriptor is handed an action, so
    /// every other special key keeps its exact shipped view tree.
    var repositionLongPressAction: (() -> Void)? = nil
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    @State private var isPressActive = false
    @State private var subtitleMovePressID: SubtitleMoveModePressID?
    /// Armed by the reposition hold so the touch-up that ends it does NOT also
    /// toggle playback. Cleared by the very release it swallows.
    @State private var suppressDeferredAction = false
    @ViewBuilder
    var body: some View {
        if firesActionOnTouchDown {
            immediateTouchButton
        } else {
            deferredButton
        }
    }

    private var deferredButton: some View {
        label()
            .foregroundStyle(deferredIconColor)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .taptionSpecialControlCellChrome(
                palette: editorInterfaceSettings.palette,
                accent: accentColor,
                backgroundFill: subtitleMoveModeIsActive
                    ? editorInterfaceSettings.palette.subtitleMoveModeControlFill
                    : backgroundFill,
                isPressed: isPressActive
            )
            .contentShape(Rectangle())
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        beginKeyboardPreservingPressIfNeeded()
                    }
                    .onEnded { _ in
                        fireDeferredActionAndEndPress()
                    }
            )
            .modifier(
                WidgetRepositionHoldModifier(
                    action: repositionLongPressAction.map { activate in
                        {
                            suppressDeferredAction = true
                            activate()
                        }
                    }
                )
            )
            .onDisappear {
                cancelKeyboardPreservingPressForDisappear()
            }
            .onReceive(
                NotificationCenter.default.publisher(
                    for: UIApplication.willResignActiveNotification
                )
            ) { _ in
                guard subtitleMoveDirection != nil else { return }
                onSubtitleMoveCancel?()
                cancelKeyboardPreservingPressForSystemInterruption()
            }
            .disabled(!enabled)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityValue(accessibilityValue ?? "")
            .accessibilityIdentifier(accessibilityID)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction {
                guard enabled else { return }
                beginKeyboardPreservingPressIfNeeded()
                fireDeferredActionAndEndPress()
            }
    }

    private var deferredIconColor: Color {
        if !enabled {
            return editorInterfaceSettings.palette.controlIslandMutedText.opacity(0.42)
        }
        if subtitleMoveModeIsActive || isPressActive {
            return subtitleMoveModeIsActive
                ? editorInterfaceSettings.palette.subtitleMoveModeControlInk
                : accentColor
        }
        return iconColorOverride ?? editorInterfaceSettings.palette.controlIslandPrimaryText
    }

    private func fireDeferredActionAndEndPress() {
        let _ = logKeyboardLifecycleFunction()
        if suppressDeferredAction {
            // The reposition hold owns this touch. Clear the latch here so the
            // NEXT tap on this button behaves completely normally.
            suppressDeferredAction = false
            endKeyboardPreservingPressIfNeeded()
            return
        }
        guard enabled else {
            endKeyboardPreservingPressIfNeeded()
            return
        }
        if let direction = subtitleMoveDirection,
           let pressID = subtitleMovePressID {
            let wasConsumed = onSubtitleMovePressEnded?(direction, pressID) ?? false
            subtitleMovePressID = nil
            if wasConsumed {
                endKeyboardPreservingPressIfNeeded()
                return
            }
        }
        if preservesKeyboardOnTouch, !isPressActive {
            beginKeyboardPreservingPressIfNeeded()
        }
        action()
        endKeyboardPreservingPressIfNeeded()
    }

    private var immediateTouchButton: some View {
        label()
            .foregroundStyle(immediateIconColor)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .taptionSpecialControlCellChrome(
                palette: editorInterfaceSettings.palette,
                accent: accentColor,
                backgroundFill: backgroundFill,
                isPressed: isPressActive
            )
            .contentShape(Rectangle())
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        fireTouchDownActionIfNeeded()
                    }
                    .onEnded { _ in
                        endTouchDownActionIfNeeded()
                    }
            )
            .onDisappear {
                cancelKeyboardPreservingPressForDisappear()
            }
            .disabled(!enabled)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityLabel)
            .accessibilityValue(accessibilityValue ?? "")
            .accessibilityIdentifier(accessibilityID)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction {
                guard enabled else { return }
                logInteraction(phase: "accessibility")
                if preservesKeyboardOnTouch {
                    onPressBegan()
                }
                action()
                if preservesKeyboardOnTouch, endsPreservationOnTouchUp {
                    onPressEnded()
                }
            }
    }

    private var immediateIconColor: Color {
        if !enabled {
            return editorInterfaceSettings.palette.controlIslandMutedText.opacity(0.42)
        }
        if isPressActive {
            return accentColor
        }
        return iconColorOverride ?? editorInterfaceSettings.palette.controlIslandPrimaryText
    }

    private func fireTouchDownActionIfNeeded() {
        let _ = logKeyboardLifecycleFunction()
        guard enabled, !isPressActive else { return }
        isPressActive = true
        logInteraction(phase: "began")
        if preservesKeyboardOnTouch {
            onPressBegan()
        }
        action()
    }

    private func endTouchDownActionIfNeeded() {
        let _ = logKeyboardLifecycleFunction()
        guard isPressActive else { return }
        isPressActive = false
        logInteraction(phase: "ended", flush: true)
        guard preservesKeyboardOnTouch, endsPreservationOnTouchUp else { return }
        onPressEnded()
    }

    private func beginKeyboardPreservingPressIfNeeded() {
        let _ = logKeyboardLifecycleFunction()
        guard !isPressActive else { return }
        isPressActive = true
        if let direction = subtitleMoveDirection {
            let pressID = SubtitleMoveModePressID()
            subtitleMovePressID = pressID
            onSubtitleMovePressBegan?(direction, pressID)
        }
        logInteraction(phase: "began")
        if preservesKeyboardOnTouch {
            onPressBegan()
        }
    }

    private func endKeyboardPreservingPressIfNeeded() {
        let _ = logKeyboardLifecycleFunction()
        guard isPressActive else { return }
        isPressActive = false
        logInteraction(phase: "ended", flush: true)
        guard preservesKeyboardOnTouch, endsPreservationOnTouchUp else { return }
        onPressEnded()
    }

    private func cancelKeyboardPreservingPressForDisappear() {
        let _ = logKeyboardLifecycleFunction()
        let wasPressActive = isPressActive
        isPressActive = false
        guard wasPressActive else { return }
        logInteraction(phase: "cancelled", flush: true)
        guard preservesKeyboardOnTouch, endsPreservationOnTouchUp else { return }
        onPressEnded()
    }

    private func cancelKeyboardPreservingPressForSystemInterruption() {
        let _ = logKeyboardLifecycleFunction()
        guard isPressActive else { return }
        isPressActive = false
        logInteraction(phase: "cancelled", flush: true)
        guard preservesKeyboardOnTouch, endsPreservationOnTouchUp else { return }
        onPressEnded()
    }

    private func logInteraction(phase: String, flush: Bool = false) {
        InteractionDiagnosticsLogger.shared.log(
            "input_touch_special_button",
            fields: [
                "action": .string(diagnosticsAction),
                "phase": .string(phase),
                "screen": .string("editor"),
                "screen_mode": .string(preservesKeyboardOnTouch ? "editor_text_editing" : "editor"),
                "input_kind": .string("touch"),
                "touch_count": .int(1),
                "is_text_editing": .bool(preservesKeyboardOnTouch),
                "preserves_keyboard": .bool(preservesKeyboardOnTouch),
                "fires_on_touch_down": .bool(firesActionOnTouchDown),
                "ends_preservation_on_touch_up": .bool(endsPreservationOnTouchUp)
            ],
            flush: flush
        )
    }
}

private extension TrackpadSpecialTouchAreaView {
    private func scriptButton(
        descriptor: TrackpadScriptKeyDescriptor,
        enabled: Bool
    ) -> some View {
        let _ = logKeyboardLifecycleFunction()
        let shouldPreserveEditingKeyboardOnPress = isEditingText && {
            switch descriptor.action {
            case .previous, .next, .cursorLeft, .cursorRight, .backspace, .space,
                 .speakerAvatarExpression:
                return true
            case .playback, .repeatPlayback, .tabTiming, .restart, .recordToggle:
                return false
            }
        }()
        let buttonIconColor: Color? = {
            if descriptor.id == "playback" {
                return accentColor
            }
            if descriptor.id == "repeat" && isSelectedSubtitleLoopPlaybackActive {
                return accentColor
            }
            if descriptor.id == "marker_memo" {
                return editorInterfaceSettings.palette.markerUnannotatedAccent
            }
            return nil
        }()
        let policyEnabled = descriptor.action.isInteractionEnabled(
            baseEnabled: enabled,
            isVideoLoaded: isVideoLoaded,
            preservesKeyboardOnPress: shouldPreserveEditingKeyboardOnPress
        )
        let isInteractionEnabled = descriptor.action == .speakerAvatarExpression
            ? enabled && isVideoLoaded && speakerAvatarTarget?.hasExpressions == true
            : policyEnabled
        let accessibilityLabel = appUILocalization.text(descriptor.accessibilityLabel)
        let isVerticalKeyboardTransfer: Bool = {
            switch descriptor.action {
            case .previous, .next:
                return true
            case .cursorLeft, .cursorRight, .backspace, .space, .playback, .repeatPlayback,
                 .tabTiming, .restart, .recordToggle, .speakerAvatarExpression:
                return false
            }
        }()
        // Owner report: the `←` / `→` one-character caret buttons do nothing,
        // while `<<` / `>>` on the same widget work.
        //
        // That split is the whole diagnosis. `<<` / `>>` are the only special
        // buttons that fire on touch-DOWN (`DragGesture.onChanged`); every
        // other one, the caret pair included, fires only from
        // `DragGesture.onEnded`. A competing gesture in this region — the
        // special column deliberately raises its zIndex over the subtitle
        // track's boundary handles for exactly that reason — can win the touch
        // after `onChanged`, and then `onEnded` never arrives: the press
        // highlights, the action never runs, and no
        // `input_touch_special_button` record is written either.
        //
        // The caret pair moves to the same touch-down lifecycle as the arrows
        // it sits next to. `endsPreservationOnTouchUp` is unchanged, so the
        // keyboard-preserving press still ends on lift, in the order
        // `moveKeyboardNavigationLeft`'s comment already assumes ("the floating
        // button's touch lifecycle owns the matching end call"). Backspace and
        // space keep the deferred lifecycle: they were not reported, and a
        // destructive key firing on touch-down is a different decision.
        let firesActionOnTouchDown: Bool = {
            if !isEditingText &&
                (descriptor.action == .previous || descriptor.action == .next) {
                return false
            }
            switch descriptor.action {
            case .previous, .next, .cursorLeft, .cursorRight:
                return true
            case .backspace, .space, .playback, .repeatPlayback, .tabTiming, .restart,
                 .recordToggle, .speakerAvatarExpression:
                return false
            }
        }()

        return SpecialTouchAreaKeyboardPreservingButton(
            enabled: isInteractionEnabled,
            preservesKeyboardOnTouch: shouldPreserveEditingKeyboardOnPress,
            endsPreservationOnTouchUp: !isVerticalKeyboardTransfer,
            firesActionOnTouchDown: firesActionOnTouchDown,
            editorInterfaceSettings: editorInterfaceSettings,
            accentColor: accentColor,
            iconColorOverride: buttonIconColor,
            backgroundFill: specialBackgroundFill,
            accessibilityID: descriptor.accessibilityID,
            accessibilityLabel: accessibilityLabel,
            diagnosticsAction: descriptor.id,
            onPressBegan: onEditingNavigationTouchBegan,
            onPressEnded: onEditingNavigationTouchEnded,
            subtitleMoveDirection: !isEditingText
                ? (descriptor.action == .previous
                    ? .previous
                    : descriptor.action == .next ? .next : nil)
                : nil,
            subtitleMoveModeIsActive: subtitleMoveModeCoordinator.isActive
                && !isEditingText
                && (descriptor.action == .previous || descriptor.action == .next),
            onSubtitleMovePressBegan: { direction, pressID in
                subtitleMoveModeCoordinator.update(actions: subtitleMoveModeActions)
                subtitleMoveModeCoordinator.pressBegan(direction, pressID: pressID)
            },
            onSubtitleMovePressEnded: { direction, pressID in
                subtitleMoveModeCoordinator.pressEnded(direction, pressID: pressID)
            },
            onSubtitleMoveCancel: {
                subtitleMoveModeCoordinator.cancel()
            },
            // Owner 07-29: play button ONLY — every other special key is handed
            // nil and keeps its shipped gesture tree untouched.
            repositionLongPressAction: descriptor.action == .playback
                ? onEnterControlColumnReposition
                : nil,
            action: {
                handleScriptAction(descriptor.action)
            }
        ) {
            scriptButtonLabel(for: descriptor)
        }
        .helpCoreTutorialAnchor(tutorialAnchor(for: descriptor))
    }

    private func tutorialAnchor(for descriptor: TrackpadScriptKeyDescriptor) -> HelpCoreTutorialAnchor? {
        switch descriptor.id {
        case "previous": .specialPrevious
        case "next": .specialNext
        case "playback": .specialPlayback
        case "repeat": .specialRepeat
        case "marker_memo": .specialMarkerMemo
        case "speaker_avatar_expression": .specialSpeakerExpression
        default: nil
        }
    }

    @ViewBuilder
    private func scriptButtonLabel(for descriptor: TrackpadScriptKeyDescriptor) -> some View {
        Group {
            if descriptor.action == .speakerAvatarExpression,
               let target = speakerAvatarTarget {
                let backgroundHex = target.settings.speakerAvatarBackgroundColorHex(
                    for: target.speakerSlotIndex
                )
                let borderStyle = target.settings.speakerAvatarBorderStyle(
                    for: target.speakerSlotIndex
                )
                SpeakerAvatarBadgeView(
                    token: target.representativeToken,
                    accentColor: SpeakerPalette.color(
                        hex: target.settings.speakerColorHex(for: target.speakerSlotIndex)
                    ),
                    size: 32,
                    cropMode: target.settings.speakerAvatarProjectConfiguration.shape.cropMode,
                    showsBorder: borderStyle.isVisible,
                    backgroundColor: backgroundHex.isEmpty
                        ? nil
                        : SpeakerPalette.color(hex: backgroundHex),
                    borderColor: SpeakerPalette.color(
                        hex: target.settings.speakerAvatarBorderColorHex(
                            for: target.speakerSlotIndex
                        )
                    ),
                    borderStyle: borderStyle,
                    squareCornerRadius: min(
                        16,
                        CGFloat(target.settings.backgroundCornerRadius) * 32 / 44
                    )
                )
            } else if descriptor.id == "space", let text = descriptor.text {
                Text(text)
                    .font(.system(size: 17, weight: .black, design: .monospaced))
                    .rotationEffect(.degrees(-90))
            } else if let text = descriptor.text {
                Text(text)
                    .font(.system(size: 15, weight: .black, design: .monospaced))
            } else if let systemName = descriptor.systemName {
                Image(systemName: systemName)
                    .font(.system(size: 12, weight: .semibold))
            }
        }
        .scaleEffect(TrackpadSpecialTouchAreaStyle.visualScale(for: descriptor.action))
        .overlay(alignment: .topLeading) {
            if descriptor.id == "record", showsRecordPremiumBadge {
                PremiumCrownBadgeView(compact: true)
                    .offset(x: -6, y: -6)
            }
        }
    }

    private func handleScriptAction(_ action: TrackpadScriptAction) {
        if editorInterfaceSettings.trackpadHapticsEnabled {
            EditorHaptics.triggerLightFeedback()
        }
        switch action {
        case .previous:
            onScriptPrevious()
        case .next:
            onScriptNext()
        case .cursorLeft:
            onCursorLeft()
        case .cursorRight:
            onCursorRight()
        case .backspace:
            onBackspace()
        case .space:
            onInsertSpace()
        case .playback:
            onTogglePlayback()
        case .repeatPlayback:
            onToggleSelectedSubtitleLoopPlayback()
        case .tabTiming:
            onTabTiming()
        case .speakerAvatarExpression:
            guard speakerAvatarTarget?.hasExpressions == true else { return }
            isSpeakerAvatarExpressionPickerPresented = true
        case .restart:
            onScriptRestart()
        case .recordToggle:
            onScriptRecordToggle()
        }
    }
}

typealias TrackpadScriptAction = TouchWidgetTrackpadControlAction

struct TrackpadScriptKeyDescriptor: Identifiable, Equatable {
    let id: String
    let systemName: String?
    let text: String?
    let accessibilityID: String
    let accessibilityLabel: String
    let action: TrackpadScriptAction

    init(
        id: String,
        systemName: String,
        accessibilityID: String,
        accessibilityLabel: String,
        action: TrackpadScriptAction
    ) {
        self.id = id
        self.systemName = systemName
        self.text = nil
        self.accessibilityID = accessibilityID
        self.accessibilityLabel = accessibilityLabel
        self.action = action
    }

    init(
        id: String,
        text: String,
        accessibilityID: String,
        accessibilityLabel: String,
        action: TrackpadScriptAction
    ) {
        self.id = id
        self.systemName = nil
        self.text = text
        self.accessibilityID = accessibilityID
        self.accessibilityLabel = accessibilityLabel
        self.action = action
    }
}

nonisolated enum TrackpadSpecialTouchMode: Equatable, Sendable {
    case playback
    case script(isRecording: Bool)
}

nonisolated struct TimelineTrackpadVoiceSurfacePolicy {
    nonisolated static func isSpecialAreaPopupVisible(
        voiceScriptIsActive: Bool,
        hasVoiceSpeechSession: Bool,
        isVoiceInputPanelVisible: Bool
    ) -> Bool {
        TaptionCoreEngine.TouchWidgetTrackpadVoiceSurfacePolicy
            .isSpecialAreaPopupVisible(
                voiceScriptIsActive: voiceScriptIsActive,
                hasVoiceSpeechSession: hasVoiceSpeechSession,
                isVoiceInputPanelVisible: isVoiceInputPanelVisible
            )
    }

    nonisolated static func specialAreaRemainsEnabled(
        isTouchWidgetPopupPresented: Bool,
        isSpecialAreaPopupVisible: Bool
    ) -> Bool {
        TaptionCoreEngine.TouchWidgetTrackpadVoiceSurfacePolicy
            .specialAreaRemainsEnabled(
                isTouchWidgetPopupPresented: isTouchWidgetPopupPresented,
                isSpecialAreaPopupVisible: isSpecialAreaPopupVisible
            )
    }

    nonisolated static func isVoiceSessionRecording(
        speechSessionPhase: VoiceSegmentSpeechInputPhase?,
        hasVoiceScriptRecordingSegment: Bool
    ) -> Bool {
        let isSpeechSessionActive: Bool?
        switch speechSessionPhase {
        case .requestingPermissions, .listening, .finalizing:
            isSpeechSessionActive = true
        case .ready, .review, .failed:
            isSpeechSessionActive = false
        case nil:
            isSpeechSessionActive = nil
        }
        return TaptionCoreEngine.TouchWidgetTrackpadVoiceSurfacePolicy
            .isVoiceSessionRecording(
                isSpeechSessionActive: isSpeechSessionActive,
                hasVoiceScriptRecordingSegment: hasVoiceScriptRecordingSegment
            )
    }

    nonisolated static func showsSpeechPanel(hasVoiceSpeechSession: Bool) -> Bool {
        TaptionCoreEngine.TouchWidgetTrackpadVoiceSurfacePolicy.showsSpeechPanel(
            hasVoiceSpeechSession: hasVoiceSpeechSession
        )
    }
}

nonisolated struct TimelineTrackpadVoiceSurfaceState: Equatable, Sendable {
    let isSpecialAreaPopupVisible: Bool
    let specialAreaRemainsEnabled: Bool
    let isVoiceSessionRecording: Bool
    let showsSpeechPanel: Bool
    let specialMode: TrackpadSpecialTouchMode

    nonisolated static func resolve(
        voiceScriptIsActive: Bool,
        hasVoiceScriptRecordingSegment: Bool,
        speechSessionPhase: VoiceSegmentSpeechInputPhase?,
        hasVoiceSpeechSession: Bool,
        isVoiceInputPanelVisible: Bool,
        isTouchWidgetPopupPresented: Bool
    ) -> Self {
        let isSpeechSessionActive: Bool?
        switch speechSessionPhase {
        case .requestingPermissions, .listening, .finalizing:
            isSpeechSessionActive = true
        case .ready, .review, .failed:
            isSpeechSessionActive = false
        case nil:
            isSpeechSessionActive = nil
        }
        let packaged = TouchWidgetTrackpadVoiceSurfaceState.resolve(
            voiceScriptIsActive: voiceScriptIsActive,
            hasVoiceScriptRecordingSegment: hasVoiceScriptRecordingSegment,
            isSpeechSessionActive: isSpeechSessionActive,
            hasVoiceSpeechSession: hasVoiceSpeechSession,
            isVoiceInputPanelVisible: isVoiceInputPanelVisible,
            isTouchWidgetPopupPresented: isTouchWidgetPopupPresented
        )
        let specialMode: TrackpadSpecialTouchMode
        switch packaged.specialMode {
        case .playback:
            specialMode = .playback
        case let .script(isRecording):
            specialMode = .script(isRecording: isRecording)
        }
        return Self(
            isSpecialAreaPopupVisible: packaged.isSpecialAreaPopupVisible,
            specialAreaRemainsEnabled: packaged.specialAreaRemainsEnabled,
            isVoiceSessionRecording: packaged.isVoiceSessionRecording,
            showsSpeechPanel: packaged.showsSpeechPanel,
            specialMode: specialMode
        )
    }
}

nonisolated enum TouchWidgetDraftDismissTarget: Equatable, Sendable {
    case silenceDraft
    case subtitleSplitDraft
    case none
}

nonisolated struct TouchWidgetDraftDismissPolicy {
    nonisolated static func showsSilenceDraftDismissOverlay(hasSilencePlayheadAddDraft: Bool) -> Bool {
        TaptionCoreEngine.TouchWidgetDraftDismissPolicy
            .showsSilenceDraftDismissOverlay(
                hasSilencePlayheadAddDraft: hasSilencePlayheadAddDraft
            )
    }

    nonisolated static func dismissTarget(
        hasSilencePlayheadAddDraft: Bool,
        hasSubtitleSplitDraft: Bool
    ) -> TouchWidgetDraftDismissTarget {
        switch TaptionCoreEngine.TouchWidgetDraftDismissPolicy.dismissTarget(
            hasSilencePlayheadAddDraft: hasSilencePlayheadAddDraft,
            hasSubtitleSplitDraft: hasSubtitleSplitDraft
        ) {
        case .silenceDraft: .silenceDraft
        case .subtitleSplitDraft: .subtitleSplitDraft
        case .none: .none
        }
    }
}

nonisolated struct TimelineTrackpadControlColumnPolicy {
    nonisolated static func usesFloatingPortraitControlColumn(
        editorUIMode: EditorUIMode?,
        keepsTouchWidgetVisibleDuringEditing: Bool
    ) -> Bool {
        TouchWidgetTrackpadControlColumnPolicy.usesFloatingPortraitControlColumn(
            isPortrait: editorUIMode?.isPortrait == true,
            keepsTouchWidgetVisibleDuringEditing: keepsTouchWidgetVisibleDuringEditing
        )
    }

    nonisolated static func speechPanelWidth(
        specialAreaWidth: CGFloat,
        mainTrackpadWidth: CGFloat
    ) -> CGFloat {
        TouchWidgetTrackpadControlColumnPolicy.speechPanelWidth(
            specialAreaWidth: specialAreaWidth,
            mainTrackpadWidth: mainTrackpadWidth
        )
    }

    nonisolated static func specialMode(
        isVoiceScriptStyleMode: Bool,
        isVoiceSessionRecording: Bool
    ) -> TrackpadSpecialTouchMode {
        switch TouchWidgetTrackpadControlColumnPolicy.specialMode(
            isVoiceScriptStyleMode: isVoiceScriptStyleMode,
            isVoiceSessionRecording: isVoiceSessionRecording
        ) {
        case .playback: .playback
        case let .script(isRecording): .script(isRecording: isRecording)
        }
    }

    nonisolated static func showsControlColumnOnLeft(
        toolColumnSide: EditorInterfaceSettings.TrackpadToolColumnSide,
        forceRightForLandscapeTextEditing: Bool = false
    ) -> Bool {
        TouchWidgetTrackpadControlColumnPolicy.showsControlColumnOnLeft(
            toolColumnIsLeft: toolColumnSide == .left,
            forceRightForLandscapeTextEditing: forceRightForLandscapeTextEditing
        )
    }

}



// 삭제 금지: 더블클릭과 싱글클릭 간섭 방지를 위해 UIKit recognizer 사용
