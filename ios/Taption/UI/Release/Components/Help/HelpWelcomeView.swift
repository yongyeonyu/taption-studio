import SwiftUI

/// The one screen between the splash and Home on a first start: the product name, one
/// line of what it does, and two ways on. "Learn on a sample" opens the throwaway
/// sample with the six first-run steps; "Start with my video" is also how the reader
/// skips. No legal text here: Help keeps the documents. Presentation and the choice's
/// consequences belong to `ContentView.swift` through `HelpFirstStartPolicy`.
struct HelpWelcomeView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var nameSize: CGFloat = 40
    @ScaledMetric(relativeTo: .body) private var bodySize = TaptionTypographyMetrics.bodyFontSize
    @ScaledMetric(relativeTo: .body) private var minimumHit: CGFloat = 50

    static let appearSeconds: Double = 0.25

    let onLearnOnSample: () -> Void
    let onStartWithOwnVideo: () -> Void

    @State private var isShown = false

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    private func text(_ key: String) -> String {
        appUILocalization.text(key: key, source: "")
    }

    var body: some View {
        ZStack {
            palette.appBackground.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: TaptionDesignMetrics.largeSpacing) {
                    Spacer(minLength: TaptionDesignMetrics.largeSpacing)
                    Text(text("help.welcome.name"))
                        .font(.system(size: nameSize, weight: .bold, design: .rounded))
                        .foregroundStyle(palette.primaryText)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("label.help.welcome.name")
                    Text(text("help.welcome.value"))
                        .font(.system(size: bodySize))
                        .foregroundStyle(palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(spacing: TaptionDesignMetrics.compactSpacing) {
                        action(
                            "help.welcome.sample",
                            systemImage: "hand.draw",
                            identifier: "button.help.welcome.sample",
                            prominent: true,
                            action: onLearnOnSample
                        )
                        action(
                            "help.welcome.own",
                            systemImage: "film",
                            identifier: "button.help.welcome.own",
                            prominent: false,
                            action: onStartWithOwnVideo
                        )
                    }
                    .padding(.top, TaptionDesignMetrics.standardSpacing)
                }
                .frame(maxWidth: 480, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, TaptionPopupMetrics.contentPadding)
                .padding(.vertical, TaptionDesignMetrics.largeSpacing)
            }
        }
        .opacity(isShown || reduceMotion ? 1 : 0)
        .onAppear {
            if reduceMotion {
                isShown = true
            } else {
                withAnimation(.easeOut(duration: Self.appearSeconds)) { isShown = true }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("screen.help.welcome")
    }

    private func action(
        _ key: String,
        systemImage: String,
        identifier: String,
        prominent: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(text(key), systemImage: systemImage)
                .font(.system(size: bodySize, weight: .semibold))
                .foregroundStyle(prominent ? palette.accentOnPrimary : palette.accentPrimary)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, TaptionDesignMetrics.standardSpacing)
                .frame(maxWidth: .infinity, minHeight: minimumHit, alignment: .leading)
                .background(prominent ? palette.accentPrimaryStrongFill : palette.subtleControlFill)
                .taptionSoftControlChrome(border: prominent ? palette.accentPrimaryStrongFill : palette.border)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}
