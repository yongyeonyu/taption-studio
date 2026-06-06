import SwiftUI
import Combine

struct SegmentToolButtonStyle: ButtonStyle {
    let editorInterfaceSettings: EditorInterfaceSettings
    let accentColor: Color
    let size: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        let isPressed = configuration.isPressed
        configuration.label
            .foregroundStyle(accentColor.opacity(editorInterfaceSettings.whiteModeEnabled ? 0.88 : 0.96))
            .frame(width: size, height: size)
            .background(editorInterfaceSettings.palette.subtleControlFill)
            .overlay(
                RoundedRectangle(cornerRadius: 0)
                    .stroke(
                        isPressed
                            ? Color.white
                            : editorInterfaceSettings.palette.subtleControlStroke,
                        lineWidth: isPressed ? 1.5 : 1
                    )
            )
            .shadow(color: isPressed ? Color.white.opacity(0.8) : Color.clear, radius: isPressed ? 3 : 0)
            .contentShape(Rectangle())
    }
}

struct SegmentToolButton: View {
    let systemName: String
    let accessibilityID: String
    let accessibilityLabel: String
    let iconAccentColor: Color?
    let size: CGFloat
    let iconSizeOverride: CGFloat?
    let fontWeightOverride: Font.Weight?
    let action: () -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    init(
        systemName: String,
        accessibilityID: String,
        accessibilityLabel: String,
        iconAccentColor: Color? = nil,
        size: CGFloat = 28,
        iconSizeOverride: CGFloat? = nil,
        fontWeightOverride: Font.Weight? = nil,
        action: @escaping () -> Void
    ) {
        self.systemName = systemName
        self.accessibilityID = accessibilityID
        self.accessibilityLabel = accessibilityLabel
        self.iconAccentColor = iconAccentColor
        self.size = size
        self.iconSizeOverride = iconSizeOverride
        self.fontWeightOverride = fontWeightOverride
        self.action = action
    }

    private var defaultAccentColor: Color {
        editorInterfaceSettings.whiteModeEnabled
            ? editorInterfaceSettings.palette.accentPrimary
            : Color(red: 0.0, green: 200.0 / 255.0, blue: 1.0)
    }

    private var resolvedAccentColor: Color {
        iconAccentColor ?? defaultAccentColor
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: iconSizeOverride ?? (size * (15.0 / 28.0)), weight: fontWeightOverride ?? .medium))
        }
        .buttonStyle(SegmentToolButtonStyle(
            editorInterfaceSettings: editorInterfaceSettings,
            accentColor: resolvedAccentColor,
            size: size
        ))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(accessibilityID)
    }
}

struct TrackpadSpecialTouchAreaView: View {
    let isVideoLoaded: Bool
    let isPlaying: Bool
    let isSelectedSubtitleLoopPlaybackActive: Bool
    let isBetaMode: Bool
    let mode: TrackpadSpecialTouchMode
    let showsRecordPremiumBadge: Bool
    let isEnabled: Bool
    let onTogglePlayback: () -> Void
    let onToggleSelectedSubtitleLoopPlayback: () -> Void
    let onScriptPrevious: () -> Void
    let onScriptNext: () -> Void
    let onScriptRestart: () -> Void
    let onScriptRecordToggle: () -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    private var accentColor: Color {
        Color.playheadAccent(
            for: .moving,
            whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
        )
    }

    var body: some View {
        ZStack {
            Rectangle()
                .fill(editorInterfaceSettings.palette.touchWidgetBase)

            switch mode {
            case .playback:
                specialGrid(isRecording: false)

            case let .script(isRecording):
                specialGrid(isRecording: isRecording)
            }
        }
        .overlay(
            Rectangle()
                .stroke(
                    editorInterfaceSettings.palette.divider.opacity(TimelineTrackpadSurfaceLayout.specialAreaStrokeOpacity),
                    lineWidth: 1
                )
        )
        .overlay {
            EmptyView()
        }
    }

    @ViewBuilder
    private func specialGrid(isRecording: Bool) -> some View {
        let rows = scriptKeyRows(isRecording: isRecording)
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 0) {
                    ForEach(row) { descriptor in
                        scriptButton(descriptor: descriptor, enabled: isEnabled)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func scriptKeyRows(isRecording: Bool) -> [[TrackpadScriptKeyDescriptor]] {
        if isBetaMode {
            return [
                [
                    TrackpadScriptKeyDescriptor(
                        id: "previous",
                        systemName: "arrow.left",
                        accessibilityID: "button.trackpad.special.previous",
                        accessibilityLabel: AppUIStrings.timelineTrackpadSpecialScriptPreviousTitle,
                        action: .previous
                    ),
                    TrackpadScriptKeyDescriptor(
                        id: "next",
                        systemName: "arrow.right",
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
                ],
                [
                    TrackpadScriptKeyDescriptor(
                        id: "record",
                        systemName: isRecording ? "stop.circle.fill" : "record.circle",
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
                ]
            ]
        }

        return [
            [
                TrackpadScriptKeyDescriptor(
                    id: "previous",
                    systemName: "arrow.left",
                    accessibilityID: "button.trackpad.special.previous",
                    accessibilityLabel: AppUIStrings.timelineTrackpadSpecialScriptPreviousTitle,
                    action: .previous
                ),
                TrackpadScriptKeyDescriptor(
                    id: "next",
                    systemName: "arrow.right",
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
    }

struct SpecialTouchAreaButtonStyle: ButtonStyle {
    let enabled: Bool
    let editorInterfaceSettings: EditorInterfaceSettings
    let accentColor: Color
    let iconColorOverride: Color?

    func makeBody(configuration: Configuration) -> some View {
        let isPressed = configuration.isPressed
        let iconColor: Color = {
            if !enabled {
                return editorInterfaceSettings.palette.mutedText.opacity(0.42)
            }
            if isPressed {
                return accentColor
            } else if let iconColorOverride {
                return iconColorOverride
            } else {
                return Color.white
            }
        }()

        configuration.label
            .foregroundStyle(iconColor)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(editorInterfaceSettings.palette.touchWidgetBase)
            .overlay(
                Rectangle()
                    .stroke(
                        isPressed
                            ? accentColor
                            : editorInterfaceSettings.palette.divider.opacity(0.32),
                        lineWidth: isPressed ? 1.5 : 0.5
                    )
            )
            .shadow(color: isPressed ? accentColor.opacity(0.6) : Color.clear, radius: isPressed ? 3 : 0)
            .contentShape(Rectangle())
    }
}

    private func scriptButton(
        descriptor: TrackpadScriptKeyDescriptor,
        enabled: Bool
    ) -> some View {
        let buttonIconColor: Color? = {
            if descriptor.id == "playback" {
                return accentColor
            }
            if descriptor.id == "repeat" && isSelectedSubtitleLoopPlaybackActive {
                return accentColor
            }
            return nil
        }()

        return Button {
            handleScriptAction(descriptor.action)
        } label: {
            Image(systemName: descriptor.systemName)
                .font(.system(size: 12, weight: .semibold))
                .overlay(alignment: .topLeading) {
                    if descriptor.id == "record", showsRecordPremiumBadge {
                        PremiumCrownBadgeView(compact: true)
                            .offset(x: -6, y: -6)
                    }
                }
        }
        .buttonStyle(SpecialTouchAreaButtonStyle(
            enabled: enabled,
            editorInterfaceSettings: editorInterfaceSettings,
            accentColor: accentColor,
            iconColorOverride: buttonIconColor
        ))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .disabled(!enabled)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(descriptor.accessibilityLabel)
        .accessibilityIdentifier(descriptor.accessibilityID)
    }

    private func handleScriptAction(_ action: TrackpadScriptAction) {
        switch action {
        case .previous:
            onScriptPrevious()
        case .next:
            onScriptNext()
        case .playback:
            onTogglePlayback()
        case .repeatPlayback:
            onToggleSelectedSubtitleLoopPlayback()
        case .restart:
            onScriptRestart()
        case .recordToggle:
            onScriptRecordToggle()
        }
    }
}

enum TrackpadScriptAction: Equatable {
    case previous
    case next
    case playback
    case repeatPlayback
    case restart
    case recordToggle
}

struct TrackpadScriptKeyDescriptor: Identifiable, Equatable {
    let id: String
    let systemName: String
    let accessibilityID: String
    let accessibilityLabel: String
    let action: TrackpadScriptAction
}

enum TrackpadSpecialTouchMode: Equatable {
    case playback
    case script(isRecording: Bool)
}

struct TimelineTrackpadVoiceSurfacePolicy {
    static func isSpecialAreaPopupVisible(
        voiceScriptIsActive: Bool,
        hasVoiceSpeechSession: Bool,
        isVoiceInputPanelVisible: Bool
    ) -> Bool {
        voiceScriptIsActive || hasVoiceSpeechSession || isVoiceInputPanelVisible
    }

    static func specialAreaRemainsEnabled(
        isTouchWidgetPopupPresented: Bool,
        isSpecialAreaPopupVisible: Bool
    ) -> Bool {
        !isTouchWidgetPopupPresented || isSpecialAreaPopupVisible
    }

    static func isVoiceSessionRecording(
        speechSessionPhase: VoiceSegmentSpeechInputPhase?,
        hasVoiceScriptRecordingSegment: Bool
    ) -> Bool {
        if let speechSessionPhase {
            switch speechSessionPhase {
            case .requestingPermissions, .listening, .finalizing:
                return true
            case .ready, .review, .failed:
                return false
            }
        }
        return hasVoiceScriptRecordingSegment
    }

    static func showsSpeechPanel(hasVoiceSpeechSession: Bool) -> Bool {
        hasVoiceSpeechSession
    }
}

struct TimelineTrackpadVoiceSurfaceState: Equatable {
    let isSpecialAreaPopupVisible: Bool
    let specialAreaRemainsEnabled: Bool
    let isVoiceSessionRecording: Bool
    let showsSpeechPanel: Bool
    let specialMode: TrackpadSpecialTouchMode

    static func resolve(
        voiceScriptIsActive: Bool,
        hasVoiceScriptRecordingSegment: Bool,
        speechSessionPhase: VoiceSegmentSpeechInputPhase?,
        hasVoiceSpeechSession: Bool,
        isVoiceInputPanelVisible: Bool,
        isTouchWidgetPopupPresented: Bool
    ) -> Self {
        let isSpecialAreaPopupVisible = TimelineTrackpadVoiceSurfacePolicy.isSpecialAreaPopupVisible(
            voiceScriptIsActive: voiceScriptIsActive,
            hasVoiceSpeechSession: hasVoiceSpeechSession,
            isVoiceInputPanelVisible: isVoiceInputPanelVisible
        )
        let specialAreaRemainsEnabled = TimelineTrackpadVoiceSurfacePolicy.specialAreaRemainsEnabled(
            isTouchWidgetPopupPresented: isTouchWidgetPopupPresented,
            isSpecialAreaPopupVisible: isSpecialAreaPopupVisible
        )
        let isVoiceSessionRecording = TimelineTrackpadVoiceSurfacePolicy.isVoiceSessionRecording(
            speechSessionPhase: speechSessionPhase,
            hasVoiceScriptRecordingSegment: hasVoiceScriptRecordingSegment
        )
        let showsSpeechPanel = TimelineTrackpadVoiceSurfacePolicy.showsSpeechPanel(
            hasVoiceSpeechSession: hasVoiceSpeechSession
        )
        let specialMode = TimelineTrackpadControlColumnPolicy.specialMode(
            isVoiceScriptStyleMode: isSpecialAreaPopupVisible,
            isVoiceSessionRecording: isVoiceSessionRecording
        )
        return Self(
            isSpecialAreaPopupVisible: isSpecialAreaPopupVisible,
            specialAreaRemainsEnabled: specialAreaRemainsEnabled,
            isVoiceSessionRecording: isVoiceSessionRecording,
            showsSpeechPanel: showsSpeechPanel,
            specialMode: specialMode
        )
    }
}

enum TouchWidgetDraftDismissTarget: Equatable {
    case silenceDraft
    case subtitleSplitDraft
    case none
}

struct TouchWidgetDraftDismissPolicy {
    static func showsSilenceDraftDismissOverlay(hasSilencePlayheadAddDraft: Bool) -> Bool {
        hasSilencePlayheadAddDraft
    }

    static func dismissTarget(
        hasSilencePlayheadAddDraft: Bool,
        hasSubtitleSplitDraft: Bool
    ) -> TouchWidgetDraftDismissTarget {
        if hasSilencePlayheadAddDraft {
            return .silenceDraft
        }
        if hasSubtitleSplitDraft {
            return .subtitleSplitDraft
        }
        return .none
    }
}

struct TimelineTrackpadControlColumnPolicy {
    static func speechPanelWidth(
        specialAreaWidth: CGFloat,
        mainTrackpadWidth: CGFloat
    ) -> CGFloat {
        min(
            max(specialAreaWidth, 170),
            max(120, mainTrackpadWidth - 10)
        )
    }

    static func specialMode(
        isVoiceScriptStyleMode: Bool,
        isVoiceSessionRecording: Bool
    ) -> TrackpadSpecialTouchMode {
        isVoiceScriptStyleMode
            ? .script(isRecording: isVoiceSessionRecording)
            : .playback
    }

    static func showsControlColumnOnLeft(
        toolColumnSide: EditorInterfaceSettings.TrackpadToolColumnSide
    ) -> Bool {
        toolColumnSide == .left
    }
}

struct DetailedWaveformView: View {
    private static let topInset: CGFloat = 0
    private static let bottomInset: CGFloat = 10

    let cache: WaveformLowResolutionCache
    let speechRanges: [WaveformSpeechRange]
    let visibleRange: ClosedRange<TimeInterval>
    let waveformDuration: TimeInterval
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        Canvas(rendersAsynchronously: true) { context, size in
            let rect = CGRect(origin: .zero, size: size)
            let drawingRect = CGRect(
                x: rect.minX,
                y: rect.minY + Self.topInset,
                width: rect.width,
                height: max(1, rect.height - Self.topInset - Self.bottomInset)
            )
            drawBaseline(in: drawingRect, context: context)
            guard let layout = WaveformVisibleRegionLayout.resolve(
                visibleRange: visibleRange,
                waveformDuration: waveformDuration
            ) else {
                return
            }
            let waveformRect = CGRect(
                x: drawingRect.minX + drawingRect.width * layout.leadingFraction,
                y: drawingRect.minY,
                width: max(1, drawingRect.width * layout.widthFraction),
                height: drawingRect.height
            )
            drawSpeechOverlayBands(
                speechRanges,
                visibleStart: layout.sampleStart,
                visibleEnd: layout.sampleEnd,
                in: waveformRect,
                context: context
            )
            let columns = cache.columns(
                width: max(1, Int((waveformRect.width * CGFloat(editorInterfaceSettings.waveformColumnWidthMultiplier)).rounded(.up))),
                visibleStart: layout.sampleStart,
                visibleEnd: layout.sampleEnd,
                maxHeight: 14,
                speechRanges: speechRanges
            )
            drawWaveformColumns(columns, in: waveformRect, context: context)
        }
        .overlay {
            Rectangle()
                .fill(Color.clear)
        }
    }

    private func drawBaseline(in rect: CGRect, context: GraphicsContext) {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        context.stroke(path, with: .color(editorInterfaceSettings.palette.divider.opacity(0.64)), lineWidth: 1)
    }

    private func drawSpeechOverlayBands(
        _ speechRanges: [WaveformSpeechRange],
        visibleStart: TimeInterval,
        visibleEnd: TimeInterval,
        in rect: CGRect,
        context: GraphicsContext
    ) {
        guard rect.width > 0, rect.height > 0 else {
            return
        }

        let slices = WaveformSpeechOverlayLayout.slices(
            speechRanges: speechRanges,
            visibleStart: visibleStart,
            visibleEnd: visibleEnd
        )
        guard !slices.isEmpty else {
            return
        }

        let overlayColor = Color.red.opacity(0.32)
        let overlayStrokeColor = Color.red.opacity(0.72)
        for slice in slices {
            let x = rect.minX + rect.width * CGFloat(slice.leadingFraction)
            let width = max(1, ceil(rect.width * CGFloat(slice.widthFraction)))
            let overlayRect = CGRect(
                x: floor(x),
                y: rect.minY,
                width: width,
                height: rect.height
            )
            let visibleOverlayRect = overlayRect.insetBy(dx: 0, dy: 1)
            context.fill(Path(visibleOverlayRect), with: .color(overlayColor))
            context.stroke(Path(visibleOverlayRect), with: .color(overlayStrokeColor), lineWidth: 0.8)
        }
    }

    private func drawWaveformColumns(
        _ columns: [WaveformCacheColumn],
        in rect: CGRect,
        context: GraphicsContext
    ) {
        guard !columns.isEmpty, rect.height > 0 else {
            return
        }

        let midY = rect.midY
        let columnWidth = max(1, rect.width / CGFloat(max(1, columns.count)))

        for (index, column) in columns.enumerated() {
            let peak = CGFloat(editorInterfaceSettings.adjustedWaveformPeak(Double(column.peak)))
            let amplitude = editorInterfaceSettings.waveformAmplitude(forPeak: Double(column.peak), availableHeight: rect.height)
            guard amplitude > 0 else { continue }
            let x = rect.minX + CGFloat(index) * columnWidth
            let columnRect = CGRect(
                x: floor(x),
                y: midY - amplitude,
                width: max(1, ceil(columnWidth)),
                height: max(1, amplitude * 2)
            )
            let color: Color
            if peak >= 0.82 {
                color = editorInterfaceSettings.whiteModeEnabled
                    ? editorInterfaceSettings.palette.accentWarning.opacity(0.86)
                    : Color.white.opacity(0.88)
            } else {
                color = editorInterfaceSettings.palette.accentPrimary.opacity(
                    editorInterfaceSettings.whiteModeEnabled
                        ? (0.42 + 0.26 * Double(peak))
                        : (0.38 + 0.48 * Double(peak))
                )
            }
            context.fill(Path(columnRect), with: .color(color))
        }
    }
}

struct WaveformSpeechOverlaySlice: Equatable {
    let leadingFraction: Double
    let widthFraction: Double
}

enum WaveformSpeechOverlayLayout {
    static func slices(
        speechRanges: [WaveformSpeechRange],
        visibleStart: TimeInterval,
        visibleEnd: TimeInterval
    ) -> [WaveformSpeechOverlaySlice] {
        let clampedStart = min(visibleStart, visibleEnd)
        let clampedEnd = max(visibleStart, visibleEnd)
        let visibleDuration = clampedEnd - clampedStart
        guard visibleDuration > 0 else {
            return []
        }

        return speechRanges.compactMap { range in
            let start = max(clampedStart, range.start)
            let end = min(clampedEnd, range.end)
            guard end > start else {
                return nil
            }

            return WaveformSpeechOverlaySlice(
                leadingFraction: (start - clampedStart) / visibleDuration,
                widthFraction: (end - start) / visibleDuration
            )
        }
    }
}

// 삭제 금지: 더블클릭과 싱글클릭 간섭 방지를 위해 UIKit recognizer 사용
