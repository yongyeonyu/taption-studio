import AVFoundation
import SwiftUI
import UIKit

// MARK: - Tutorial page
//
// One page = one step of the edit. The page always leads with WHAT THE APP
// LOOKS LIKE (a real captured screenshot) and WHAT THE STEP LOOKS LIKE IN
// MOTION (a recorded clip of the app performing it), then the copy, then the
// detailed operator surface for that step. A reader who only watches the clips
// still ends up with a finished export.

struct HelpTutorialPageView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    let step: HelpTutorialStep
    let stepCount: Int
    /// Reference topics, used to resolve the gesture slides a step points at.
    let referenceTopics: [HelpTopic]
    let language: HelpLanguage
    /// Opens the generated follow-along sample in the editor; shown on the
    /// open-media step only.
    var onOpenTutorialSample: ((URL) -> Void)? = nil

    @State private var samplePreparation: SamplePreparation = .idle

    private enum SamplePreparation: Equatable {
        case idle
        case preparing
        case failed
    }

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
                header
                mediaSection
                if step.id == HelpTutorialPageView.sampleStepID, onOpenTutorialSample != nil {
                    sampleSection
                }
                copySection
                if !resolvedGestures.isEmpty || !resolvedShortcuts.isEmpty {
                    detailsSection
                }
            }
            .padding(.horizontal, HelpLayoutMetrics.horizontalMargin(horizontalSizeClass))
            .padding(.top, TaptionDesignMetrics.standardPadding)
            .padding(.bottom, 28)
        }
        .background(palette.scrollSurface(replacingDark: palette.appBackground))
        .accessibilityIdentifier("panel.help.tutorial_step.\(step.id)")
    }

    static let sampleStepID = "help-tutorial-02-open-media"

    // MARK: Follow-along sample

    private var sampleSection: some View {
        let metrics = TaptionButtonFamily.listRowAction.metrics
        return VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
            Button {
                prepareSample()
            } label: {
                HStack(spacing: 8) {
                    if samplePreparation == .preparing {
                        ProgressView()
                    } else {
                        Image(systemName: "play.rectangle")
                    }
                    Text(localized(
                        samplePreparation == .preparing
                            ? "help.tutorial.sample.preparing" : "help.tutorial.sample.button",
                        ""
                    ))
                }
                .font(.system(size: metrics.fontSize, weight: metrics.fontWeight))
                .padding(.horizontal, metrics.horizontalPadding)
                .frame(minHeight: metrics.minimumHitHeight)
                .background(palette.subtleControlFill)
                .taptionSoftControlChrome(border: palette.border)
            }
            .buttonStyle(.plain)
            .foregroundStyle(palette.accentPrimary)
            .disabled(samplePreparation == .preparing)
            .accessibilityIdentifier("button.help.tutorial_sample")

            Text(localized(
                samplePreparation == .failed
                    ? "help.tutorial.sample.failed" : "help.tutorial.sample.note",
                ""
            ))
            .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .regular))
            .foregroundStyle(palette.chromeInk(0.72))
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func prepareSample() {
        guard samplePreparation != .preparing, let onOpenTutorialSample else { return }
        samplePreparation = .preparing
        Task {
            do {
                let url = try await HelpTutorialSampleMedia.prepare(for: language)
                samplePreparation = .idle
                onOpenTutorialSample(url)
            } catch {
                samplePreparation = .failed
            }
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            // A numeric readout, not translatable copy: `verbatim` keeps it out
            // of the localization scanner.
            HStack(spacing: TaptionDesignMetrics.microSpacing) {
                Text(localized("help.tutorial.step", "Step"))
                Text(verbatim: "\(step.index) / \(stepCount)")
            }
            .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                .foregroundStyle(palette.accentPrimary.opacity(0.85))
                .accessibilityIdentifier("label.help.tutorial_step_position")

            Text(step.title)
                .font(.system(size: TaptionTypographyMetrics.screenTitleFontSize, weight: .semibold))
                .foregroundStyle(palette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("label.help.tutorial_step_title")

            Text(step.phase.localizedTitle(using: appUILocalization))
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                .foregroundStyle(palette.chromeInk(0.55))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: Media — real UI screen + recorded example clip

    @ViewBuilder
    private var mediaSection: some View {
        let screenshot = HelpTutorialMediaPolicy.resolvedScreenshotName(
            for: step,
            assetExists: { UIImage(named: $0) != nil }
        )
        let clip = HelpTutorialMediaPolicy.clipURL(for: step)
        let frameDirectory = HelpRecordedEditorPlaybackPolicy.bundleURL(
            for: step.id,
            language: language,
            paletteIdentity: editorInterfaceSettings.paletteIdentity,
            whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
        )

        if screenshot == nil && clip == nil && frameDirectory == nil {
            // Nothing captured yet: keep the page readable and shaped like the
            // rest, but do not invent a picture.
            EmptyView()
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: TaptionDesignMetrics.standardSpacing) {
                    screenCard(screenshot)
                    clipCard(clip, frameDirectory: frameDirectory)
                }
                VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
                    screenCard(screenshot)
                    clipCard(clip, frameDirectory: frameDirectory)
                }
            }
        }
    }

    private func mediaCard<Content: View>(
        title: String,
        identifier: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
            Text(title)
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                .foregroundStyle(palette.chromeInk(0.5))

            content()
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(palette.cardBorder, lineWidth: TaptionDesignMetrics.standardBorderWidth)
                )
                .background(palette.cardBackground)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier(identifier)
    }

    private func screenCard(_ name: String?) -> some View {
        mediaCard(
            title: localized("help.tutorial.screen", "Screen"),
            identifier: "card.help.tutorial_screen"
        ) {
            Group {
                if let name, let image = UIImage(named: name) {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .accessibilityLabel(Text(step.title))
                } else {
                    emptyMediaBox(
                        text: localized("help.tutorial.screen_pending", "Screen capture pending"),
                        systemImage: "photo"
                    )
                }
            }
        }
    }

    private func clipCard(_ url: URL?, frameDirectory: URL?) -> some View {
        mediaCard(
            title: localized("help.tutorial.demo", "Demo"),
            identifier: "card.help.tutorial_clip"
        ) {
            Group {
                if let frameDirectory {
                    HelpRecordedEditorReplayView(
                        directory: frameDirectory,
                        language: language,
                        gestureKinds: HelpGestureOverlayPolicy.kinds(forStepID: step.id)
                    )
                } else if let url {
                    HelpTutorialClipView(url: url, language: language)
                } else {
                    emptyMediaBox(
                        text: localized("help.tutorial.demo_pending", "Recording pending"),
                        systemImage: "video.slash"
                    )
                }
            }
        }
    }

    private func emptyMediaBox(text: String, systemImage: String) -> some View {
        VStack(spacing: TaptionDesignMetrics.compactSpacing) {
            Image(systemName: systemImage)
                .font(.system(size: TaptionTypographyMetrics.screenTitleFontSize, weight: .semibold))
            Text(text)
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .regular))
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(palette.chromeInk(0.35))
        .frame(maxWidth: .infinity)
        .frame(height: 120)
        .background(palette.chromeWash(0.02))
    }

    // MARK: Copy

    private var copySection: some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
            if !step.goal.isEmpty {
                VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                    Text(localized("help.tutorial.goal", "Goal"))
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary.opacity(0.8))
                    Text(step.goal)
                        .font(.system(size: TaptionTypographyMetrics.panelTitleFontSize, weight: .semibold))
                        .foregroundStyle(palette.primaryText)
                        .lineSpacing(HelpLayoutMetrics.bodyLineSpacing)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(TaptionDesignMetrics.standardPadding)
                .background(palette.accentPrimary.opacity(0.06))
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.popupSectionCornerRadius,
                        style: .continuous
                    )
                )
                .accessibilityIdentifier("panel.help.tutorial_goal")
            }

            ForEach(Array(step.bullets.enumerated()), id: \.element.id) { index, bullet in
                HStack(alignment: .top, spacing: 12) {
                    Text("\(index + 1)")
                        .font(TaptionTypographyMetrics.timecodeFont(size: TaptionTypographyMetrics.timecodeFontSize, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary.opacity(0.9))
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(palette.accentPrimary.opacity(0.10)))
                        .overlay(
                            Circle()
                                .stroke(palette.accentPrimary.opacity(0.35), lineWidth: 1)
                        )
                        .padding(.top, 2)
                        .accessibilityHidden(true)

                    Text(bullet.description)
                        .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .regular))
                        .foregroundStyle(palette.chromeInk(0.92))
                        .lineSpacing(HelpLayoutMetrics.bodyLineSpacing)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("help.tutorial.bullet.\(bullet.id)")
            }
        }
    }

    // MARK: Details — gestures and shortcuts for this step

    private var resolvedGestures: [HelpSlide] {
        let bySlideID = referenceTopics
            .flatMap(\.slides)
            .reduce(into: [String: HelpSlide]()) { partial, slide in
                if partial[slide.id] == nil { partial[slide.id] = slide }
            }
        return step.gestureSlideIDs.compactMap { bySlideID[$0] }
    }

    private var resolvedShortcuts: [KeyboardShortcutCatalog.Shortcut] {
        guard !step.shortcutIDs.isEmpty else { return [] }
        let wanted = Set(step.shortcutIDs)
        return KeyboardShortcutCatalog.shortcuts.filter { wanted.contains($0.id) }
    }

    @ViewBuilder
    private var detailsSection: some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
            Text(localized("help.tutorial.details", "Details"))
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                .foregroundStyle(palette.primaryText)

            let gestures = resolvedGestures
            if !gestures.isEmpty {
                VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                    Text(localized("help.tutorial.gestures", "Trackpad & touch gestures"))
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                        .foregroundStyle(palette.chromeInk(0.5))

                    ForEach(gestures) { slide in
                        HStack(alignment: .top, spacing: 12) {
                            HelpTouchWidgetGestureIllustration(slideID: slide.id)
                                .frame(width: 132)
                            Text(slide.description)
                                .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .regular))
                                .foregroundStyle(palette.chromeInk(0.88))
                                .lineSpacing(HelpLayoutMetrics.bodyLineSpacing)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("help.tutorial.gesture.\(slide.id)")
                    }
                }
            }

            let shortcuts = resolvedShortcuts
            if !shortcuts.isEmpty {
                VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                    Text(localized("help.tutorial.shortcuts", "Keyboard shortcuts"))
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                        .foregroundStyle(palette.chromeInk(0.5))

                    ForEach(shortcuts) { shortcut in
                        HStack(alignment: .firstTextBaseline, spacing: TaptionDesignMetrics.standardSpacing) {
                            Text(shortcut.keys.joined(separator: " · "))
                                .font(TaptionTypographyMetrics.timecodeFont(size: TaptionTypographyMetrics.timecodeFontSize, weight: .semibold))
                                .foregroundStyle(palette.accentPrimary)
                                .frame(minWidth: 110, alignment: .leading)
                            Text(shortcutTitle(shortcut))
                                .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .regular))
                                .foregroundStyle(palette.chromeInk(0.88))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("help.tutorial.shortcut.\(shortcut.id)")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(TaptionDesignMetrics.standardPadding)
        .background(palette.cardBackground)
        .clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.popupSectionCornerRadius,
                style: .continuous
            )
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.popupSectionCornerRadius,
                style: .continuous
            )
            .stroke(palette.cardBorder, lineWidth: TaptionDesignMetrics.standardBorderWidth)
        )
        .accessibilityIdentifier("panel.help.tutorial_details")
    }

    private func shortcutTitle(_ shortcut: KeyboardShortcutCatalog.Shortcut) -> String {
        AppUILocalization(language: language).text(
            key: shortcut.titleKey,
            source: shortcut.titleFallback
        )
    }

    private func localized(_ key: String, _ source: String) -> String {
        appUILocalization.text(key: key, source: source)
    }
}

// MARK: - Step list

struct HelpTutorialStepListView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    let steps: [HelpTutorialStep]
    @Binding var selectedStepID: String

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
                    ForEach(HelpTutorialCatalog.phases(from: steps)) { phase in
                        let phaseSteps = steps.filter { $0.phase == phase }
                        VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                            Text(phase.localizedTitle(using: appUILocalization))
                                .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                                .foregroundStyle(palette.chromeInk(0.48))
                                .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                                .padding(.top, TaptionDesignMetrics.standardSpacing)

                            ForEach(phaseSteps) { step in
                                stepButton(step)
                                    .id(step.id)
                            }
                        }
                    }
                }
                .padding(.bottom, 16)
            }
            .onChange(of: selectedStepID) { _, next in
                proxy.scrollTo(next, anchor: .center)
            }
        }
        .background(palette.scrollSurface(replacingDark: palette.appBackground))
        .accessibilityIdentifier("panel.help.tutorial_step_list")
    }

    private func stepButton(_ step: HelpTutorialStep) -> some View {
        let selected = step.id == selectedStepID
        let metrics = TaptionButtonFamily.listRowAction.metrics
        return Button {
            selectedStepID = step.id
        } label: {
            HStack(alignment: .top, spacing: TaptionDesignMetrics.compactSpacing) {
                Text("\(step.index)")
                    .font(TaptionTypographyMetrics.timecodeFont(size: TaptionTypographyMetrics.timecodeFontSize, weight: .semibold))
                    .foregroundStyle(selected ? palette.accentPrimary : palette.chromeInk(0.5))
                    .frame(width: 20, height: 20)
                    .background(
                        Circle().fill(selected
                            ? palette.accentPrimary.opacity(0.16)
                            : palette.chromeWash(0.04))
                    )
                    .accessibilityHidden(true)

                Text(step.title)
                    .font(.system(size: metrics.fontSize, weight: .semibold))
                    .foregroundStyle(selected ? palette.accentPrimary : palette.chromeInk(0.76))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, metrics.horizontalPadding)
            .frame(minHeight: metrics.minimumHitHeight, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: metrics.cornerRadius)
                    .fill(selected
                        ? palette.accentPrimary.opacity(0.12)
                        : palette.chromeWash(0.025))
            )
            .overlay(
                RoundedRectangle(cornerRadius: metrics.cornerRadius)
                    .stroke(selected
                        ? palette.accentPrimary.opacity(0.78)
                        : palette.chromeInk(0.10), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 10)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("button.help.tutorial_step.\(step.id)")
    }
}

// MARK: - Looping clip

/// A silent, looping recording of the app performing one tutorial step.
///
/// Autoplay is suppressed under Reduce Motion and while the scene is inactive;
/// the reader keeps full control through the replay/pause button.
private struct HelpTutorialClipView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let url: URL
    let language: HelpLanguage

    @State private var isPlaying = true

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    var body: some View {
        let metrics = TaptionButtonFamily.listRowAction.metrics
        VStack(spacing: 0) {
            HelpTutorialClipPlayer(url: url, isPlaying: isPlaying && isActive)
                .aspectRatio(16.0 / 10.0, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .accessibilityLabel(
                    AppUILocalization(language: language)
                        .text(key: "help.tutorial.demo", source: "Demo")
                )
                .accessibilityIdentifier("video.help.tutorial_clip")

            HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                Text(
                    AppUILocalization(language: language).text(
                        key: "help.tutorial.notice",
                        source: "Looped screen recording."
                    )
                )
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .regular))
                .foregroundStyle(palette.chromeInk(0.55))
                .lineLimit(2)

                Spacer(minLength: 0)

                Button {
                    isPlaying.toggle()
                } label: {
                    Text(
                        isPlaying
                            ? AppUILocalization(language: language)
                                .text(key: "help.tutorial.pause", source: "Pause")
                            : AppUILocalization(language: language)
                                .text(key: "help.tutorial.play", source: "Play")
                    )
                    .padding(.horizontal, metrics.horizontalPadding)
                    .frame(minHeight: 28)
                    .background(palette.subtleControlFill)
                    .taptionSoftControlChrome(border: palette.border)
                }
                .buttonStyle(.plain)
                .font(.system(size: metrics.fontSize, weight: metrics.fontWeight))
                .foregroundStyle(palette.accentPrimary)
                .accessibilityIdentifier("button.help.tutorial_clip_toggle")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
        .onAppear { isPlaying = !reduceMotion }
        .onDisappear { isPlaying = false }
        .onChange(of: reduceMotion) { _, newValue in
            if newValue { isPlaying = false }
        }
    }

    private var isActive: Bool {
        scenePhase == .active
    }
}

private final class HelpTutorialClipHostingView: UIView {
    private let playerLayer = AVPlayerLayer()
    private var queuePlayer: AVQueuePlayer?
    private var looper: AVPlayerLooper?

    var isPlaying: Bool = true {
        didSet { applyPlayback() }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        playerLayer.videoGravity = .resizeAspect
        layer.addSublayer(playerLayer)
        backgroundColor = .clear
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(url: URL) {
        guard queuePlayer == nil else { return }
        let item = AVPlayerItem(url: url)
        let player = AVQueuePlayer(playerItem: item)
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        looper = AVPlayerLooper(player: player, templateItem: item)
        queuePlayer = player
        playerLayer.player = player
        applyPlayback()
    }

    func tearDown() {
        queuePlayer?.pause()
        looper?.disableLooping()
        looper = nil
        playerLayer.player = nil
        queuePlayer = nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        playerLayer.frame = bounds
    }

    private func applyPlayback() {
        guard let queuePlayer else { return }
        if isPlaying {
            queuePlayer.play()
        } else {
            queuePlayer.pause()
        }
    }
}

private struct HelpTutorialClipPlayer: UIViewRepresentable {
    let url: URL
    let isPlaying: Bool

    func makeUIView(context: Context) -> HelpTutorialClipHostingView {
        let view = HelpTutorialClipHostingView()
        view.configure(url: url)
        return view
    }

    func updateUIView(_ uiView: HelpTutorialClipHostingView, context: Context) {
        uiView.isPlaying = isPlaying
    }

    static func dismantleUIView(_ uiView: HelpTutorialClipHostingView, coordinator: ()) {
        uiView.tearDown()
    }
}
