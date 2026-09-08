import SwiftUI

/// Owner 2026-07-29: a small `?` badge in the corner of the trackpad and of the
/// ruler, each opening a popup that explains that surface.
///
/// # Where the owner puts screenshots and text
///
/// These popups are NOT a bespoke content format. They render an ordinary
/// `HelpTopic`, so the whole existing authoring pipeline applies:
///
///   * TEXT — `Language/screens/help.json`, entries whose `topicID` is
///     `help-touch-widget` (trackpad) or `help-timeline-segments` (ruler).
///     Edit the `eng` / `kor` fields, then run
///     `python3 ios/Scripts/build_localization.py write`.
///   * IMAGES — drop a PNG imageset into `ios/Taption/Assets.xcassets` named
///     exactly the slide's `imageName` (e.g. `help_touch_widget_overview`).
///     No Swift or JSON edit is needed: the slide already carries the name, and
///     `HelpScreenView.resolvedSlideImageName` renders the picture only once the
///     asset actually exists. Until then the slide shows as a text-only card, so
///     dropping a file in is the entire operation.
///   * MORE SLIDES — append another `helpSlide` entry with the next
///     `slideOrder` / `slideID` and its own `imageName`.
///
/// The layout is deliberately the same `HelpTopicDetailView` the full Help
/// screen uses, so a screenshot authored for one reads identically in the other.
struct ContextHelpPopupView: View {
    let surface: ContextHelpBadgePolicy.Surface
    let onDismiss: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    private var panelWidth: CGFloat {
        horizontalSizeClass == .compact ? 340 : 520
    }

    /// The authored topic, localized. `nil` while the owner has not written the
    /// topic yet — the popup then shows the "coming soon" line rather than an
    /// empty box, so a missing topic is visible instead of silent.
    private var topic: HelpTopic? {
        let language = appUILocalization.language
        guard let source = ContextHelpTopicPolicy.topic(
            for: surface,
            in: HelpContent.topics
        ) else {
            return nil
        }
        return language.immediateLocalizedTopics(from: [source]).first ?? source
    }

    @ViewBuilder
    var body: some View {
        if surface == .trackpad {
            HelpScreenView(language: appUILocalization.language, showsGuideTabs: true,
                           onClose: onDismiss)
                .accessibilityIdentifier(surface.popupAccessibilityIdentifier)
        } else {
            contextBody
        }
    }

    private var contextBody: some View {
        ZStack {
            palette.overlayScrim
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: onDismiss)
                .accessibilityHidden(true)

            VStack(spacing: 0) {
                header
                Divider().background(palette.border)
                if let topic {
                    HelpTopicDetailView(topic: topic)
                } else {
                    Text(
                        appUILocalization.text(
                            key: "contextHelp.empty",
                            source: "This guide is being written."
                        )
                    )
                    .font(TaptionPopupTextRole.body.font)
                    .foregroundStyle(palette.mutedText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                }
            }
            .frame(width: panelWidth)
            .frame(maxHeight: 560)
            .taptionMainScreenPopupChrome(palette: palette)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(surface.popupAccessibilityIdentifier)
        }
    }

    private var header: some View {
        HStack(spacing: TaptionPopupMetrics.rowSpacing) {
            Text(topic?.title ?? appUILocalization.text(
                key: surface.accessibilityLabelKey,
                source: surface.accessibilityLabelFallback
            ))
            .taptionPopupTextStyle(.title, palette: palette)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(action: onDismiss) {
                Text(
                    appUILocalization.text(
                        key: "help.close",
                        source: AppUIStrings.helpCloseTitle
                    )
                )
                .font(TaptionPopupTextRole.action.font)
                .foregroundStyle(palette.accentPrimaryStroke)
                .padding(
                    .horizontal,
                    TaptionButtonFamily.listRowAction.metrics.horizontalPadding
                )
                .frame(height: TaptionPopupMetrics.rowHeight)
                .background(palette.subtleControlFill)
                .taptionSoftControlChrome(border: palette.border)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("button.context_help.done")
        }
        .padding(.horizontal, TaptionPopupMetrics.contentPadding)
        .padding(.vertical, TaptionPopupMetrics.rowSpacing)
    }
}

/// A `?` badge together with the popup it opens.
///
/// One self-contained unit so each of the three host widgets places a badge with
/// a single expression and none of them has to own presentation state. The popup
/// is presented app-modally (`fullScreenCover` + a clear presentation background)
/// rather than as a local `.overlay`: two of the three hosts are only a few
/// hundred points tall, so an in-place overlay would be clipped, while the clear
/// background keeps the editor visible behind the popup's own scrim.
struct ContextHelpBadgeOverlay: View {
    let surface: ContextHelpBadgePolicy.Surface

    @State private var isPresented = false

    var body: some View {
        ContextHelpBadgeButton(surface: surface) {
            isPresented = true
        }
        .fullScreenCover(isPresented: $isPresented) {
            ContextHelpPopupView(surface: surface) {
                isPresented = false
            }
            .presentationBackground(.clear)
        }
    }
}

/// The `?` glyph itself.
///
/// Sized from `ContextHelpBadgePolicy` (not from local literals) so the touch
/// rect the ruler registers as a scrub-exclusion is provably the same rect the
/// user sees. Palette tokens only — no colour literals — so it reads in both the
/// dark and the white theme.
struct ContextHelpBadgeButton: View {
    let surface: ContextHelpBadgePolicy.Surface
    let action: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    private var badgeAccent: Color {
        surface == .trackpad
            ? palette.globalCanvasContextHelpBadgeAccent
            : palette.contextHelpBadgeAccent
    }

    var body: some View {
        Button(action: action) {
            Text(verbatim: "?")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(badgeAccent)
                .frame(
                    width: ContextHelpBadgePolicy.badgeSize,
                    height: ContextHelpBadgePolicy.badgeSize
                )
                .background(
                    Circle().fill(
                        palette.contextHelpBadgeFill(
                            onGlobalCanvas: surface == .trackpad
                        )
                    )
                )
                .overlay(
                    Circle().stroke(badgeAccent, lineWidth: 1)
                )
                .frame(
                    width: ContextHelpBadgePolicy.touchTargetSize,
                    height: ContextHelpBadgePolicy.touchTargetSize
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(surface.accessibilityIdentifier)
        .accessibilityLabel(
            appUILocalization.text(
                key: surface.accessibilityLabelKey,
                source: surface.accessibilityLabelFallback
            )
        )
    }
}
