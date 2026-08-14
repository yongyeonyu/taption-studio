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

/// Every destination a reposition swipe can preview and commit to.
struct WidgetRepositionDragPlan {
    struct Destination: Identifiable {
        let id: String
        let offset: CGFloat
        let commit: () -> Void
    }

    let destinations: [Destination]

    /// Compatibility seam for the control-column's existing one-destination
    /// horizontal reposition plan.
    init(destinationOffset: CGFloat, commit: @escaping () -> Void) {
        destinations = [
            Destination(id: "legacy", offset: destinationOffset, commit: commit)
        ]
    }

    init(
        currentPosition: EditorInterfaceSettings.PlaybackWidgetPosition,
        positionOffsets: [EditorInterfaceSettings.PlaybackWidgetPosition: CGFloat],
        commit: @escaping (EditorInterfaceSettings.PlaybackWidgetPosition) -> Void
    ) {
        destinations = EditorInterfaceSettings.PlaybackWidgetPosition.allCases.compactMap {
            position in
            guard position != currentPosition,
                  let offset = positionOffsets[position],
                  offset.isFinite else {
                return nil
            }
            return Destination(
                id: position.rawValue,
                offset: offset,
                commit: { commit(position) }
            )
        }
    }

    var destinationOffsets: [CGFloat] {
        destinations.map(\.offset)
    }

    func resolution(
        translation: CGFloat
    ) -> WidgetRepositionGesturePolicy.CandidateResolution {
        WidgetRepositionGesturePolicy.candidateResolution(
            translation: translation,
            destinationOffsets: destinationOffsets
        )
    }

    func previewOffset(translation: CGFloat) -> CGFloat {
        WidgetRepositionGesturePolicy.previewOffset(
            translation: translation,
            destinationOffsets: destinationOffsets
        )
    }

    func commit(
        _ resolution: WidgetRepositionGesturePolicy.CandidateResolution
    ) {
        guard WidgetRepositionGesturePolicy.commitsOnRelease(resolution.snapState),
              let index = resolution.candidateIndex,
              destinations.indices.contains(index) else {
            return
        }
        destinations[index].commit()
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
                        controller.updateResolution(plan.resolution(translation: travel))
                    }
                    .onEnded { value in
                        let travel = translation(value.translation)
                        let resolution = plan.resolution(translation: travel)
                        // Owner: "위치를 바꾸면 즉시 종료" — a committed move ends
                        // the mode, and so does a cancelled swipe. Either way the
                        // highlight never outlives the gesture.
                        if WidgetRepositionGesturePolicy.commitsOnRelease(
                            resolution.snapState
                        ) {
                            plan.commit(resolution)
                            controller.deactivate(reason: "committed")
                        } else {
                            controller.deactivate(reason: "cancelled")
                        }
                        onTranslationChanged(0)
                    },
                including: .all
            )
        } else {
            content
        }
    }
}
