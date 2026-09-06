import SwiftUI

nonisolated enum EditorThemePreviewLayout {
    static let iPadPortraitCanvasSize = CGSize(width: 768, height: 1024)
    static let iPadPortraitAspectRatio: CGFloat =
        iPadPortraitCanvasSize.width / iPadPortraitCanvasSize.height

    static func aspectFitScale(
        contentSize: CGSize = iPadPortraitCanvasSize,
        viewportSize: CGSize
    ) -> CGFloat {
        guard contentSize.width.isFinite,
              contentSize.height.isFinite,
              viewportSize.width.isFinite,
              viewportSize.height.isFinite,
              contentSize.width > 0,
              contentSize.height > 0,
              viewportSize.width > 0,
              viewportSize.height > 0 else {
            return 1
        }
        return min(
            viewportSize.width / contentSize.width,
            viewportSize.height / contentSize.height
        )
    }

    static func boundedOffset(
        _ value: CGSize,
        viewportSize: CGSize,
        fittedScale: CGFloat,
        zoomScale: CGFloat
    ) -> CGSize {
        guard viewportSize.width > 0, viewportSize.height > 0 else { return .zero }
        let renderedWidth = iPadPortraitCanvasSize.width * fittedScale * zoomScale
        let renderedHeight = iPadPortraitCanvasSize.height * fittedScale * zoomScale
        let maximumX = max(0, (renderedWidth - viewportSize.width) / 2)
        let maximumY = max(0, (renderedHeight - viewportSize.height) / 2)
        return CGSize(
            width: min(maximumX, max(-maximumX, value.width)),
            height: min(maximumY, max(-maximumY, value.height))
        )
    }
}

/// A read-only editor preview laid out by the same iPad portrait geometry
/// policy as the app and rendered through the regular app palette adapters.
struct EditorThemePreviewScene: View {
    let settings: EditorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @State private var scale: CGFloat = 1
    @State private var committedScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var committedOffset: CGSize = .zero
    @State private var viewportSize: CGSize = .zero

    private var palette: EditorChromePalette { settings.palette }
    private var percent: Int { Int((scale * 100).rounded()) }

    private static let previewVideoState = VideoPresentationState.preview
    private static let previewEditorLayout =
        EditorWidgetLayoutBuilder.makePadPortraitIntegratedLayout(
            for: EditorThemePreviewLayout.iPadPortraitCanvasSize
        )
    private static let previewTimelineLayout = TimelineViewportLayout(
        viewportWidth: EditorThemePreviewLayout.iPadPortraitCanvasSize.width,
        contentWidth: EditorThemePreviewLayout.iPadPortraitCanvasSize.width,
        contentOffsetX: 0,
        playheadContentX: EditorThemePreviewLayout.iPadPortraitCanvasSize.width / 2,
        playheadScreenX: EditorThemePreviewLayout.iPadPortraitCanvasSize.width / 2,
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

            previewViewport
        }
        .padding(10)
        .background(palette.panelBackground)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(palette.border, lineWidth: 1)
        )
    }

    private var previewViewport: some View {
        GeometryReader { proxy in
            let fittedScale = EditorThemePreviewLayout.aspectFitScale(
                viewportSize: proxy.size
            )

            ZStack {
                palette.surfaceRecessed

                previewContent
                    .scaleEffect(fittedScale * scale)
                    .offset(offset)
                    .accessibilityHidden(true)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .contentShape(Rectangle())
            .gesture(
                MagnificationGesture()
                    .onChanged { value in
                        scale = boundedScale(committedScale * value)
                        offset = EditorThemePreviewLayout.boundedOffset(
                            offset,
                            viewportSize: proxy.size,
                            fittedScale: fittedScale,
                            zoomScale: scale
                        )
                    }
                    .onEnded { _ in
                        committedScale = scale
                        committedOffset = offset
                    }
            )
            .simultaneousGesture(
                DragGesture()
                    .onChanged { value in
                        offset = EditorThemePreviewLayout.boundedOffset(
                            CGSize(
                                width: committedOffset.width + value.translation.width,
                                height: committedOffset.height + value.translation.height
                            ),
                            viewportSize: proxy.size,
                            fittedScale: fittedScale,
                            zoomScale: scale
                        )
                    }
                    .onEnded { _ in committedOffset = offset }
            )
            .onAppear { updateViewportSize(proxy.size) }
            .onChange(of: proxy.size) { _, newSize in
                updateViewportSize(newSize)
            }
        }
        .aspectRatio(EditorThemePreviewLayout.iPadPortraitAspectRatio, contentMode: .fit)
        .frame(maxWidth: .infinity)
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
        .accessibilityIdentifier("preview.settings.custom_theme.ipad_portrait")
    }

    private var previewContent: some View {
        let subtitleFrame = previewFrame(for: .subtitleEditor)
        let playerFrame = previewFrame(for: .videoPlayer)
        let waveformFrame = previewFrame(for: .waveform)
        let segmentsFrame = previewFrame(for: .subtitleSegments)
        let bottomMenuFrame = previewFrame(for: .bottomMenu)

        return ZStack(alignment: .topLeading) {
            palette.appBackground

            previewSubtitlePanel
                .frame(width: subtitleFrame.width, height: subtitleFrame.height)
                .position(x: subtitleFrame.midX, y: subtitleFrame.midY)

            playerPreview
                .frame(width: playerFrame.width, height: playerFrame.height)
                .position(x: playerFrame.midX, y: playerFrame.midY)

            Rectangle()
                .fill(palette.divider)
                .frame(
                    width: EditorLayoutSplitHandleMetrics.thickness,
                    height: subtitleFrame.height
                )
                .position(
                    x: subtitleFrame.maxX + EditorLayoutSplitHandleMetrics.thickness / 2,
                    y: subtitleFrame.midY
                )

            timelinePreview
                .frame(width: waveformFrame.width, height: waveformFrame.height)
                .position(x: waveformFrame.midX, y: waveformFrame.midY)

            previewSegmentsPanel
                .frame(width: segmentsFrame.width, height: segmentsFrame.height)
                .position(x: segmentsFrame.midX, y: segmentsFrame.midY)

            touchControlsPreview
                .frame(width: bottomMenuFrame.width, height: bottomMenuFrame.height)
                .position(x: bottomMenuFrame.midX, y: bottomMenuFrame.midY)

            popupPreview
                .frame(width: 250)
                .position(x: playerFrame.midX, y: 112)
        }
        .frame(
            width: EditorThemePreviewLayout.iPadPortraitCanvasSize.width,
            height: EditorThemePreviewLayout.iPadPortraitCanvasSize.height
        )
        .background(palette.appBackground)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(palette.border, lineWidth: 4)
        )
        .environment(\.editorInterfaceSettings, settings)
    }

    private func previewFrame(for kind: EditorWidgetKind) -> CGRect {
        Self.previewEditorLayout.specs.first { $0.kind == kind }?.frame ?? .zero
    }

    private var previewSubtitlePanel: some View {
        VStack(spacing: 0) {
            previewPanelHeader(
                previewText(AppUIStrings.settingsAccentThemePreviewSubtitle),
                systemNames: ["magnifyingglass", "ellipsis"]
            )

            VStack(spacing: 10) {
                subtitlePreview
                previewSubtitleRow(time: "00:00.00", isActive: true)
                previewSubtitleRow(time: "00:02.18", isActive: false)
                previewSubtitleRow(time: "00:05.06", isActive: false)
                Spacer(minLength: 0)
            }
            .padding(12)
        }
        .background(palette.panelBackground)
        .overlay(Rectangle().stroke(palette.border, lineWidth: 1))
        .clipped()
    }

    private func previewPanelHeader(_ title: String, systemNames: [String]) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
            Spacer(minLength: 0)
            ForEach(systemNames, id: \.self) { systemName in
                Image(systemName: systemName)
            }
        }
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(palette.primaryText)
        .padding(.horizontal, 12)
        .frame(height: EditorTopChromePresentation.topMenuBarHeight)
        .background(palette.topMenuBarBackground)
    }

    private func previewSubtitleRow(time: String, isActive: Bool) -> some View {
        HStack(spacing: 8) {
            Text(time)
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(palette.secondaryText)
                .frame(width: 58, alignment: .leading)
            TimelineSubtitleSegmentStaticTileView(
                text: previewText(AppUIStrings.settingsAccentThemePreviewSubtitle),
                isActive: isActive,
                hasUnsavedTextChange: false,
                edgeInset: 7,
                softWrapLineLimit: 1
            )
        }
        .frame(height: 48)
    }

    private var playerPreview: some View {
        VStack(spacing: 0) {
            previewPanelHeader(
                "Taption Studio",
                systemNames: ["rectangle.split.3x1", "ellipsis"]
            )

            ZStack(alignment: .topTrailing) {
                palette.surfaceRecessed

                CenterPlaybackOverlayView(systemName: "play.fill")
                    .allowsHitTesting(false)

                PlaybackPositionBadgeView(
                    timeText: Self.previewVideoState.timeText,
                    frameText: Self.previewVideoState.frameText
                )
                .padding(12)
                .allowsHitTesting(false)
            }
        }
        .overlay(Rectangle().stroke(palette.border, lineWidth: 1))
        .accessibilityElement(children: .contain)
        .clipped()
    }

    private var subtitlePreview: some View {
        SettingsPopupCard {
            StyledSubtitleTextView(
                text: previewText(AppUIStrings.settingsAccentThemePreviewSubtitle),
                settings: SubtitleStyleSettings(),
                compact: false,
                presentationContainerWidth: 350,
                presentationContainerHeight: 64,
                presentationReferenceWidth: 350
            )
            .frame(height: 64)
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
            .frame(height: 32)
            .allowsHitTesting(false)

            WaveformFallbackTimelineView(
                totalFrames: Self.previewVideoState.totalFrames,
                fps: Self.previewVideoState.fps,
                layout: Self.previewTimelineLayout,
                message: previewText(AppUIStrings.waveformFallbackMessage),
                messagePlacement: .inlineTimelineContent,
                drawsGrid: true
            )
            .frame(maxHeight: .infinity)
            .allowsHitTesting(false)
        }
        .background(palette.toolbarBackground)
        .overlay(Rectangle().stroke(palette.border, lineWidth: 1))
        .clipped()
    }

    private var previewSegmentsPanel: some View {
        ZStack(alignment: .topLeading) {
            palette.surfaceRecessed

            VStack(spacing: 12) {
                previewClipLane
                previewSubtitleLane(widths: [220, 278, 152], activeIndex: 1)
                previewSubtitleLane(widths: [174, 332, 144], activeIndex: 0)
                previewSubtitleLane(widths: [258, 214, 178], activeIndex: 2)
                Spacer(minLength: 0)
            }
            .padding(14)
            .padding(.trailing, 54)

            previewToolRail
                .frame(width: 48)
                .padding(.top, 14)
                .padding(.trailing, 8)
                .frame(maxWidth: .infinity, alignment: .trailing)

            Rectangle()
                .fill(palette.accentPrimaryStroke)
                .frame(width: 2)
                .padding(.vertical, 8)
                .offset(x: EditorThemePreviewLayout.iPadPortraitCanvasSize.width / 2)
        }
        .overlay(Rectangle().stroke(palette.border, lineWidth: 1))
        .clipped()
    }

    private var previewClipLane: some View {
        HStack(spacing: 2) {
            previewClipBlock(width: 236, selected: false)
            previewClipBlock(width: 270, selected: true)
            previewClipBlock(width: 144, selected: false)
        }
        .frame(height: 82)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.toolbarBackground)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    private func previewClipBlock(width: CGFloat, selected: Bool) -> some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(selected ? palette.selectedControlFill : palette.subtleControlFill)
            .frame(width: width)
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .stroke(
                        selected ? palette.accentPrimaryStroke : palette.border,
                        lineWidth: selected ? 2 : 1
                    )
            )
    }

    private func previewSubtitleLane(widths: [CGFloat], activeIndex: Int) -> some View {
        HStack(spacing: 2) {
            ForEach(Array(widths.enumerated()), id: \.offset) { index, width in
                TimelineSubtitleSegmentStaticTileView(
                    text: previewText(AppUIStrings.settingsAccentThemePreviewSubtitle),
                    isActive: index == activeIndex,
                    hasUnsavedTextChange: false,
                    edgeInset: 7,
                    softWrapLineLimit: 2
                )
                .frame(width: width)
            }
        }
        .frame(height: 72)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var previewToolRail: some View {
        VStack(spacing: 8) {
            ForEach(
                ["plus", "minus", "scissors", "slider.horizontal.3"],
                id: \.self
            ) { systemName in
                SegmentToolButton(
                    systemName: systemName,
                    accessibilityID: "preview.tool.\(systemName)",
                    accessibilityLabel: previewText(AppUIStrings.settingsAccentThemePreviewTitle),
                    size: 36,
                    action: {}
                )
            }
            Spacer(minLength: 0)
        }
        .padding(6)
        .background(palette.toolbarBackground)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .allowsHitTesting(false)
    }

    private var touchControlsPreview: some View {
        HStack(spacing: 10) {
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
        .padding(.horizontal, 12)
        .background(palette.toolbarBackground)
        .overlay(Rectangle().stroke(palette.border, lineWidth: 1))
        .allowsHitTesting(false)
    }

    private var popupPreview: some View {
        SettingsPopupCard {
            Label(
                previewText(AppUIStrings.settingsAccentThemePreviewPopup),
                systemImage: "exclamationmark.triangle.fill"
            )
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(palette.accentWarning)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 6)

            HStack(spacing: 7) {
                Text(previewText(AppUIStrings.settingsAccentThemePreviewSubtitle))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.primaryText)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(palette.selectedControlFill)
                    .overlay(
                        RoundedRectangle(cornerRadius: 5)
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

    private func updateViewportSize(_ newSize: CGSize) {
        viewportSize = newSize
        let fittedScale = EditorThemePreviewLayout.aspectFitScale(viewportSize: newSize)
        let clampedOffset = EditorThemePreviewLayout.boundedOffset(
            offset,
            viewportSize: newSize,
            fittedScale: fittedScale,
            zoomScale: scale
        )
        offset = clampedOffset
        committedOffset = clampedOffset
    }

    private func fit() {
        scale = 1
        committedScale = 1
        offset = .zero
        committedOffset = .zero
    }

    private func reset() {
        fit()
    }

    private func zoomIn() {
        setScale(scale + 0.1)
    }

    private func zoomOut() {
        setScale(scale - 0.1)
    }

    private func setScale(_ newScale: CGFloat) {
        scale = boundedScale(newScale)
        committedScale = scale
        let fittedScale = EditorThemePreviewLayout.aspectFitScale(
            viewportSize: viewportSize
        )
        let clampedOffset = EditorThemePreviewLayout.boundedOffset(
            offset,
            viewportSize: viewportSize,
            fittedScale: fittedScale,
            zoomScale: scale
        )
        offset = clampedOffset
        committedOffset = clampedOffset
    }
}
