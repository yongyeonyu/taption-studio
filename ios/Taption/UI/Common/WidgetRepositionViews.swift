import SwiftUI

/// Owner 07-29: "이동할 부분에 미리 1픽셀 점선을 (컬러색상에 맞게) 표시해서 사용자가
/// 거기로 이동하게 유도. 해당 위치 근처에 오면 스냅되게"
///
/// Draws the destination as a **one physical pixel** dashed rule in the theme
/// accent, offset from the widget's current centre. It turns solid once the
/// finger is inside the snap radius, so "close enough to release" is visible
/// rather than guessed.
struct WidgetRepositionDestinationGuide: View {
    enum Axis {
        case vertical
        case horizontal
    }

    let axis: Axis
    /// Signed distance from the widget's current centre to the destination.
    let offset: CGFloat
    let isSnapped: Bool
    let displayScale: CGFloat

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        // `accentPrimary` is the theme accent at full strength and does NOT
        // branch on white mode, so the same token stays legible on the light
        // panel and the dark toolbar alike. The resting outline token
        // (`accentPrimaryOutline`, alpha 0.18/0.38) would vanish on white.
        let color = editorInterfaceSettings.palette.accentPrimary
        let hairline = WidgetRepositionGesturePolicy.hairlineWidth(displayScale: displayScale)

        GeometryReader { proxy in
            Path { path in
                switch axis {
                case .vertical:
                    let y = proxy.size.height / 2 + offset
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: proxy.size.width, y: y))
                case .horizontal:
                    let x = proxy.size.width / 2 + offset
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: proxy.size.height))
                }
            }
            .stroke(
                color,
                style: StrokeStyle(
                    lineWidth: hairline,
                    dash: isSnapped ? [] : [4, 4]
                )
            )
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The destination a reposition swipe would commit to.
struct WidgetRepositionDragPlan {
    let destinationOffset: CGFloat
    let commit: () -> Void

    init(destinationOffset: CGFloat, commit: @escaping () -> Void) {
        self.destinationOffset = destinationOffset
        self.commit = commit
    }

    var direction: CGFloat { destinationOffset < 0 ? -1 : 1 }
    var distance: CGFloat { abs(destinationOffset) }

    func snapState(translation: CGFloat) -> WidgetRepositionGesturePolicy.SnapState {
        WidgetRepositionGesturePolicy.snapState(
            translation: translation,
            destinationDirection: direction,
            destinationDistance: distance
        )
    }
}

/// Attaches the reposition swipe ONLY while the mode is active.
///
/// Same reasoning as `WidgetRepositionHoldModifier`: when the mode is off the
/// view tree is byte-identical to the shipped one, so no existing drag,
/// scrub or button gesture can be affected by a recognizer that is not there.
struct WidgetRepositionDragModifier: ViewModifier {
    let isActive: Bool
    /// Projects the drag translation onto the widget's axis.
    let translation: (CGSize) -> CGFloat
    let plan: WidgetRepositionDragPlan?
    @ObservedObject var controller: EditorWidgetRepositionController
    var onTranslationChanged: (CGFloat) -> Void = { _ in }

    func body(content: Content) -> some View {
        if isActive, let plan {
            content.simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let travel = translation(value.translation)
                        onTranslationChanged(travel)
                        controller.updateSnapState(plan.snapState(translation: travel))
                    }
                    .onEnded { value in
                        let travel = translation(value.translation)
                        let state = plan.snapState(translation: travel)
                        onTranslationChanged(0)
                        // Owner: "위치를 바꾸면 즉시 종료" — a committed move ends
                        // the mode, and so does a cancelled swipe. Either way the
                        // highlight never outlives the gesture.
                        if WidgetRepositionGesturePolicy.commitsOnRelease(state) {
                            plan.commit()
                            controller.deactivate(reason: "committed")
                        } else {
                            controller.deactivate(reason: "cancelled")
                        }
                    },
                including: .all
            )
        } else {
            content
        }
    }
}
