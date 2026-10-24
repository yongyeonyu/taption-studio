import SwiftUI

/// A Help slide's before/after animation.
///
/// Owner 2026-09-16: "모든 기능을 나열하고 핵심 부분에 대해 도움말을 애니메이션 +
/// 설명으로 하고 애니메이션은 전/후 차이가 보이게."
///
/// How the difference is made visible — three things at once, because any one
/// alone is easy to miss:
///
///   1. The BEFORE state stays on screen as a faint ghost (the same scene drawn
///      at `progress == 0`) while the live scene animates away from it.
///   2. The region the action changes is ringed with a dashed accent rectangle,
///      so the eye is told where to look instead of left to compare two pictures.
///   3. A 전 / 후 chip pair lights the phase the animation is in, so a reader
///      who looked away knows whether they are seeing "before" or "after".
///
/// The animation then HOLDS the after state for ~0.9 s before looping: a loop
/// that snaps back instantly is exactly what makes people miss the change.
///
/// Localization: the two chip labels come from `Language/screens/help.json`
/// (`help.animation.before` / `help.animation.after`) like every other Help
/// string, so they follow the device language; the drawing itself is
/// language-independent. Reduce Motion plays the action once and holds the
/// result, and the scene never animates off-screen (`scenePhase`).
struct HelpFeatureAnimationView: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric(relativeTo: .body) private var illustrationHeight: CGFloat = 132

    let slideID: String

    @State private var isOnScreen = false
    @State private var animationStartTime: TimeInterval = 0
    @State private var reducedMotionCompleted = false

    private static let framesPerSecond = 12
    private static let holdSeconds: TimeInterval = 0.9

    private var scene: HelpFeatureScene? {
        HelpFeatureAnimationPolicy.scene(for: slideID)
    }

    private var duration: TimeInterval {
        guard let scene else { return 1 }
        return HelpFeatureAnimationPolicy.duration(for: scene)
    }

    private var cycle: TimeInterval { duration + Self.holdSeconds }

    private var style: HelpSceneStyle {
        let palette = editorInterfaceSettings.palette
        return HelpSceneStyle(
            card: palette.touchWidgetBase,
            border: palette.touchWidgetBorder,
            accent: palette.accentPrimary,
            track: palette.mutedText,
            ink: palette.chromeInk(0.72),
            warning: palette.accentAlert
        )
    }

    var body: some View {
        Group {
            if let scene {
                animatedBody(for: scene)
            }
        }
    }

    @ViewBuilder
    private func animatedBody(for scene: HelpFeatureScene) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            let active = isOnScreen && scenePhase == .active
            TimelineView(
                    .animation(
                        minimumInterval: 1.0 / Double(Self.framesPerSecond),
                        paused: !active
                    )
                ) { timeline in
                    let progress = Self.progress(
                        elapsed: active
                            ? timeline.date.timeIntervalSinceReferenceDate - animationStartTime
                            : 0,
                        duration: duration,
                        cycle: cycle,
                        reduceMotion: reduceMotion,
                        completed: reducedMotionCompleted
                    )
                    Canvas { context, size in
                        draw(scene, in: &context, size: size, progress: progress)
                    }
                    .frame(height: illustrationHeight)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }

                HStack(spacing: 6) {
                    phaseChip(title: text("help.animation.before", "Before"), emphasis: .before)
                    Image(systemName: "arrow.right")
                        .font(.system(size: TaptionTypographyMetrics.compactPreviewFontSize, weight: .semibold))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                    phaseChip(title: text("help.animation.after", "After"), emphasis: .after)
                }
                .padding(.bottom, TaptionDesignMetrics.snugSpacing)
        }
            .onAppear {
                isOnScreen = true
                animationStartTime = Date.timeIntervalSinceReferenceDate
            }
            .onDisappear {
                isOnScreen = false
                reducedMotionCompleted = false
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                "\(text("help.animation.before", "Before")) → \(text("help.animation.after", "After")): \(scene.id)"
            )
            .accessibilityIdentifier("animation.help.\(slideID)")
    }

    // MARK: - Drawing

    private func draw(
        _ scene: HelpFeatureScene,
        in context: inout GraphicsContext,
        size: CGSize,
        progress: Double
    ) {
        // 1. the ghost — where the editor was before the action.
        context.opacity = 0.30
        HelpFeatureSceneDrawing.draw(
            scene, context: &context, size: size, progress: 0, style: style
        )
        // 2. the live state.
        context.opacity = 1
        HelpFeatureSceneDrawing.draw(
            scene, context: &context, size: size, progress: progress, style: style
        )
        // 3. ring what changed.
        let ring = HelpFeatureSceneDrawing.highlightRect(scene, size: size)
        let ringOpacity = 0.25 + 0.65 * progress
        context.stroke(
            Path(roundedRect: ring, cornerRadius: 4),
            with: .color(style.warning.opacity(ringOpacity)),
            style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])
        )
    }

    // MARK: - Timing

    /// Loops with a hold at the end. Reduce Motion plays once and parks on the
    /// after state, which is the state that carries the information.
    private static func progress(
        elapsed: TimeInterval,
        duration: TimeInterval,
        cycle: TimeInterval,
        reduceMotion: Bool,
        completed: Bool
    ) -> Double {
        if reduceMotion {
            guard !completed else { return 1 }
            return min(max(elapsed, 0) / duration, 1)
        }
        guard elapsed.isFinite, elapsed > 0 else { return 0 }
        return min(elapsed.truncatingRemainder(dividingBy: cycle) / duration, 1)
    }

    // MARK: - Chrome

    private enum Emphasis {
        case before, after
    }

    /// Static 전 / 후 pair. The animation itself carries the phase — a chip that
    /// flickers between states every second is noise, so these simply name the
    /// two ends of the arrow the reader is watching.
    private func phaseChip(title: String, emphasis: Emphasis) -> some View {
        let filled = emphasis == .after ? style.warning : editorInterfaceSettings.palette.mutedText
        return Text(title)
            .font(.system(size: TaptionTypographyMetrics.compactPreviewFontSize, weight: .semibold))
            .foregroundStyle(filled)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                Capsule(style: .continuous).fill(filled.opacity(0.14))
            )
            .overlay(
                Capsule(style: .continuous).stroke(filled.opacity(0.5), lineWidth: 1)
            )
    }

    private func text(_ key: String, _ source: String) -> String {
        appUILocalization.text(key: key, source: source)
    }
}
