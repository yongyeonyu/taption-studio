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
        viewportWidth: 142,
        contentWidth: 142,
        contentOffsetX: 0,
        playheadContentX: 71,
        playheadScreenX: 71,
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
            previewTopBar

            HStack(spacing: 4) {
                previewToolRail

                VStack(spacing: 4) {
                    playerPreview
                    timelinePreview
                }
                .frame(width: 142)

                previewSubtitlePanel
            }
            .padding(5)
            .frame(maxHeight: .infinity)
            .background(palette.appBackground)

            touchControlsPreview
                .padding(.horizontal, 5)
                .padding(.bottom, 5)
        }
        .frame(width: 264, height: 198)
        .background(palette.appBackground)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(palette.border, lineWidth: 3)
        )
        .overlay(alignment: .topTrailing) {
            popupPreview
                .frame(width: 92)
                .padding(.top, 27)
                .padding(.trailing, 7)
        }
        .environment(\.editorInterfaceSettings, settings)
    }

    private var previewTopBar: some View {
        HStack(spacing: 5) {
            Circle().fill(palette.destructiveAccent).frame(width: 7, height: 7)
            Text("Taption Studio")
                .font(.system(size: 9, weight: .semibold))
            Spacer()
            Image(systemName: "rectangle.split.3x1")
            Image(systemName: "ellipsis")
        }
        .foregroundStyle(palette.primaryText)
        .padding(.horizontal, 8)
        .frame(height: 23)
        .background(palette.topMenuBarBackground)
    }

    private var previewToolRail: some View {
        VStack(spacing: 5) {
            ForEach(["folder", "captions.bubble", "scissors", "slider.horizontal.3"], id: \.self) {
                Image(systemName: $0)
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(
                        $0 == "captions.bubble" ? palette.accentPrimary : palette.secondaryText
                    )
                    .frame(width: 22, height: 22)
                    .background(
                        $0 == "captions.bubble"
                            ? palette.selectedControlFill
                            : palette.subtleControlFill
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
            Spacer(minLength: 0)
        }
        .frame(width: 26)
        .padding(.vertical, 3)
        .background(palette.toolbarBackground)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    }

    private var previewSubtitlePanel: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(previewText(AppUIStrings.settingsAccentThemePreviewSubtitle))
                .font(.system(size: 8, weight: .semibold))
                .foregroundStyle(palette.primaryText)

            subtitlePreview

            ForEach(0..<3, id: \.self) { index in
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(index == 0 ? palette.selectedControlFill : palette.subtleControlFill)
                    .frame(height: index == 0 ? 25 : 18)
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(index == 0 ? palette.accentPrimary : palette.mutedText)
                            .frame(width: index == 0 ? 46 : 34, height: 3)
                            .padding(.leading, 5)
                    }
            }
            Spacer(minLength: 0)
        }
        .padding(5)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.panelBackground)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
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
        .frame(height: 76)
        .accessibilityElement(children: .contain)
    }

    private var subtitlePreview: some View {
        SettingsPopupCard {
            StyledSubtitleTextView(
                text: previewText(AppUIStrings.settingsAccentThemePreviewSubtitle),
                settings: SubtitleStyleSettings(),
                compact: true,
                presentationContainerWidth: 72,
                presentationContainerHeight: 24,
                presentationReferenceWidth: 72
            )
            .frame(height: 24)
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
            .frame(height: 22)
            .allowsHitTesting(false)

            WaveformFallbackTimelineView(
                totalFrames: Self.previewVideoState.totalFrames,
                fps: Self.previewVideoState.fps,
                layout: Self.previewTimelineLayout,
                message: previewText(AppUIStrings.waveformFallbackMessage),
                messagePlacement: .inlineTimelineContent,
                drawsGrid: true
            )
            .frame(height: 24)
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
