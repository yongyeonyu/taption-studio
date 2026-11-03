import SwiftUI

// Hands-on tutorial preview (HLPLND1103): the step card shows one gesture spec as a
// small loop. Drawing comes from the gesture spec through HelpGestureSceneRenderer.

/// A small looping animation of one gesture spec, without controls. Reduce
/// Motion shows the last phase's key frame.
struct HelpGestureLoopThumbnail: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var isOnScreen = false

    let spec: HelpGestureSpec
    let copy: HelpGuideCopy
    /// Draws a hand on the touches, for a preview read without any other text.
    var showsHand = false

    /// The hand hangs from the touch nearest the stage's bottom right, its fingertip
    /// (the top left of `hand.point.up.left.fill`) on that finger's ring, so it covers
    /// none of the numbered finger circles the renderer drew: one finger keeps its
    /// number, two and three read their order from the circles while the hand still
    /// says a hand makes them.
    private func drawHand(_ frame: HelpGestureFrame, in context: inout GraphicsContext, size: CGSize) {
        guard showsHand, !frame.fingers.isEmpty else { return }
        let scale = size.width / spec.stage.width
        let anchorFinger = frame.fingers.max { ($0.point.x + $0.point.y) < ($1.point.x + $1.point.y) } ?? frame.fingers[0]
        let touch = CGPoint(x: anchorFinger.point.x * scale, y: anchorFinger.point.y * scale)
        // The renderer's finger ring: radius 15 plus its 2.5 pt stroke.
        let ringRadius: CGFloat = 16.25
        let side = min(size.width * 0.16, 30)
        let fingertip = CGPoint(
            x: touch.x + ringRadius * CGFloat(0.5).squareRoot(),
            y: touch.y + ringRadius * CGFloat(0.5).squareRoot()
        )
        let hand = context.resolve(
            Text(Image(systemName: "hand.point.up.left.fill"))
                .font(.system(size: side))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
        )
        context.draw(
            hand,
            at: CGPoint(x: min(fingertip.x, size.width - side), y: min(fingertip.y, size.height - side)),
            anchor: .topLeading
        )
    }

    var body: some View {
        let renderer = HelpGestureSceneRenderer(
            spec: spec,
            palette: editorInterfaceSettings.palette,
            units: HelpGestureRenderUnits(
                points: copy.text("help.guidebook.gesture.ui.unit.points") ?? "",
                seconds: copy.text("help.guidebook.gesture.ui.unit.seconds") ?? ""
            )
        )
        Group {
            if reduceMotion {
                Canvas { context, size in
                    var drawing = context
                    renderer.draw(spec.frame(at: spec.phases.last?.keyTime ?? 0), in: &drawing, size: size)
                }
            } else {
                // Paused off screen and while the app is inactive, as the full player is:
                // the summary page keeps about twenty of these alive at once.
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !(isOnScreen && scenePhase == .active))) { timeline in
                    Canvas { context, size in
                        var drawing = context
                        let loop = max(spec.duration, 0.1)
                        let time = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: loop)
                        let frame = spec.frame(at: time)
                        renderer.draw(frame, in: &drawing, size: size)
                        drawHand(frame, in: &drawing, size: size)
                    }
                }
            }
        }
        .aspectRatio(spec.stage.width / spec.stage.height, contentMode: .fit)
        .onAppear { isOnScreen = true }
        .onDisappear { isOnScreen = false }
        .accessibilityHidden(true)
    }
}
