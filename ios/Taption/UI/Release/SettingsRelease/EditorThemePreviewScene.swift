import SwiftUI

/// A read-only, representative editor surface for the custom-theme draft.
/// It intentionally resolves every color through the regular app palette
/// adapter, so the preview cannot become a second theme system.
struct EditorThemePreviewScene: View {
    let settings: EditorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @State private var scale: CGFloat = 1
    @State private var committedScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var committedOffset: CGSize = .zero

    private var palette: EditorChromePalette { settings.palette }
    private var percent: Int { Int((scale * 100).rounded()) }

    private static let previewVideoState = VideoPresentationState.preview
    private static let previewTimelineLayout = TimelineViewportLayout(
        viewportWidth: 232,
        contentWidth: 232,
        contentOffsetX: 0,
        playheadContentX: 116,
        playheadScreenX: 116,
        isPlayheadVisible: true
    )

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(previewText(AppUIStrings.settingsAccentThemePreviewTitle))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.primaryText)
                Spacer(minLength: 2)
                Button(previewText(AppUIStrings.settingsAccentThemePreviewFitTitle), action: fit)
                Button(previewText(AppUIStrings.settingsAccentThemePreviewResetTitle), action: reset)
                Button(action: zoomIn) {
                    Image(systemName: "plus")
                }
                    .accessibilityLabel(previewText(AppUIStrings.settingsAccentThemePreviewZoomInTitle))
                Button(action: zoomOut) {
                    Image(systemName: "minus")
                }
                    .accessibilityLabel(previewText(AppUIStrings.settingsAccentThemePreviewZoomOutTitle))
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(palette.primaryText)

            ZStack {
                previewContent
                    .scaleEffect(scale)
                    .offset(offset)
                    .accessibilityHidden(true)
                    .gesture(
                        MagnificationGesture()
                            .onChanged { value in
                                scale = boundedScale(committedScale * value)
                            }
                            .onEnded { _ in committedScale = scale }
                    )
                    .simultaneousGesture(
                        DragGesture()
                            .onChanged { value in
                                offset = boundedOffset(
                                    CGSize(
                                        width: committedOffset.width + value.translation.width,
                                        height: committedOffset.height + value.translation.height
                                    )
                                )
                            }
                            .onEnded { _ in committedOffset = offset }
                    )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .background(palette.surfaceRecessed)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(previewText(AppUIStrings.settingsAccentThemePreviewAccessibilityLabel))
            .accessibilityValue(
                appUILocalization.text(
                    AppUIStrings.settingsAccentThemePreviewZoomValueTemplate,
                    replacements: ["{percent}": String(percent)]
                )
            )
        }
        .padding(10)
        .background(palette.panelBackground)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
    }

    private var previewContent: some View {
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                Circle().fill(palette.destructiveAccent).frame(width: 7, height: 7)
                Text("Taption Studio")
                    .font(.system(size: 9, weight: .semibold))
                Spacer()
                Image(systemName: "ellipsis")
            }
            .foregroundStyle(palette.primaryText)
            .padding(8)
            .background(palette.topMenuBarBackground)

            VStack(alignment: .leading, spacing: 7) {
                playerPreview
                subtitlePreview
                timelinePreview
                touchControlsPreview
                popupPreview
            }
            .padding(9)
            .background(palette.appBackground)
        }
        .frame(width: 250)
        .environment(\.editorInterfaceSettings, settings)
    }

    private var playerPreview: some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 4)
                .fill(palette.surfaceRecessed)

            CenterPlaybackOverlayView(systemName: "play.fill", compact: true)
                .allowsHitTesting(false)

            PlaybackPositionBadgeView(
                timeText: Self.previewVideoState.timeText,
                frameText: Self.previewVideoState.frameText,
                compact: true
            )
            .padding(5)
            .allowsHitTesting(false)
        }
        .frame(height: 66)
        .accessibilityElement(children: .contain)
    }

    private var subtitlePreview: some View {
        SettingsPopupCard {
            StyledSubtitleTextView(
                text: previewText(AppUIStrings.settingsAccentThemePreviewSubtitle),
                settings: SubtitleStyleSettings(),
                compact: true,
                presentationContainerWidth: 220,
                presentationContainerHeight: 32,
                presentationReferenceWidth: 220
            )
            .frame(height: 32)
        }
        .allowsHitTesting(false)
    }

    private var timelinePreview: some View {
        VStack(spacing: 0) {
            TimelineRulerView(
                videoState: Self.previewVideoState,
                totalFrames: Self.previewVideoState.totalFrames,
                layout: Self.previewTimelineLayout,
                retainedWindow: nil
            )
            .frame(height: 31)
            .allowsHitTesting(false)

            WaveformFallbackTimelineView(
                totalFrames: Self.previewVideoState.totalFrames,
                fps: Self.previewVideoState.fps,
                layout: Self.previewTimelineLayout,
                message: previewText(AppUIStrings.waveformFallbackMessage),
                messagePlacement: .inlineTimelineContent,
                drawsGrid: true
            )
            .frame(height: 36)
            .allowsHitTesting(false)
        }
        .background(palette.toolbarBackground)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    }

    private var touchControlsPreview: some View {
        SettingsPopupCard {
            HStack(spacing: 5) {
                SegmentToolButton(
                    systemName: "backward.end.fill",
                    accessibilityID: "preview.touch.previous",
                    accessibilityLabel: previewText(AppUIStrings.settingsTrackpadHapticsTitle),
                    action: {}
                )
                SegmentToolButton(
                    systemName: "play.fill",
                    accessibilityID: "preview.touch.play",
                    accessibilityLabel: previewText(AppUIStrings.settingsAccentThemePreviewTitle),
                    iconAccentColor: palette.accentPrimary,
                    action: {}
                )
                SegmentToolButton(
                    systemName: "trash.fill",
                    accessibilityID: "preview.touch.delete",
                    accessibilityLabel: previewText(AppUIStrings.settingsAccentThemeDeleteTitle),
                    iconAccentColor: palette.destructiveAccent,
                    action: {}
                )
                Spacer(minLength: 0)
                PrimaryEditorFooterActionButton(
                    title: previewText(AppUIStrings.commonApplyTitle),
                    isEnabled: false,
                    action: {}
                )
            }
        }
        .allowsHitTesting(false)
    }

    private var popupPreview: some View {
        SettingsPopupCard {
            Label(
                previewText(AppUIStrings.settingsAccentThemePreviewPopup),
                systemImage: "exclamationmark.triangle.fill"
            )
            .font(.system(size: 9, weight: .medium))
            .foregroundStyle(palette.accentWarning)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 3)

            HStack(spacing: 5) {
                Text(previewText(AppUIStrings.settingsAccentThemePreviewSubtitle))
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(palette.primaryText)
                    .padding(5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.selectedControlFill)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(palette.accentPrimaryBorder, lineWidth: 1)
                    )
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(palette.infoAccentColor)
            }
        }
        .allowsHitTesting(false)
    }

    private func boundedScale(_ value: CGFloat) -> CGFloat {
        min(2.5, max(0.65, value))
    }

    private func previewText(_ source: String) -> String {
        appUILocalization.text(source)
    }

    private func boundedOffset(_ value: CGSize) -> CGSize {
        CGSize(width: min(90, max(-90, value.width)), height: min(140, max(-140, value.height)))
    }

    private func fit() {
        scale = 1
        committedScale = 1
        offset = .zero
        committedOffset = .zero
    }

    private func reset() {
        scale = 1
        committedScale = 1
        offset = .zero
        committedOffset = .zero
    }

    private func zoomIn() {
        scale = boundedScale(scale + 0.1)
        committedScale = scale
    }

    private func zoomOut() {
        scale = boundedScale(scale - 0.1)
        committedScale = scale
    }
}
