import SwiftUI

struct SubtitleSegmentMoveInsertionCursorView: View {
    let startX: CGFloat
    let endX: CGFloat
    let topY: CGFloat
    let bottomY: CGFloat
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        let height = max(1, bottomY - topY)
        let leftX = min(startX, endX)
        let rightX = max(startX, endX)
        let width = max(2, rightX - leftX)

        ZStack {
            Rectangle()
                .fill(editorInterfaceSettings.palette.clipEmphasisAccent.opacity(0.28))
                .overlay(
                    Rectangle()
                        .stroke(editorInterfaceSettings.palette.clipEmphasisAccent.opacity(0.96), lineWidth: 2)
                )
                .frame(width: width, height: height)
        }
        .position(x: leftX + width / 2, y: topY + height / 2)
        .shadow(color: editorInterfaceSettings.palette.clipEmphasisAccent.opacity(0.42), radius: 5, x: 0, y: 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

enum TimelineBoundaryDragCoordinateSpace {
    static let name = "subtitle-boundary-drag-content"
}
