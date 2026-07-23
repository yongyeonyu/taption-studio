import SwiftUI

struct EditorFrameHostView<Content: View>: View {
    let layout: EditorFrameLayout
    let content: (EditorFrameSlot) -> Content
    @Environment(\.appUILocalization) private var appUILocalization

    init(
        layout: EditorFrameLayout,
        @ViewBuilder content: @escaping (EditorFrameSlot) -> Content
    ) {
        self.layout = layout
        self.content = content
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(layout.slots) { slot in
                slotView(for: slot)
            }
        }
        .frame(width: layout.containerSize.width, height: layout.containerSize.height, alignment: .topLeading)
    }

    @ViewBuilder
    private func slotView(for slot: EditorFrameSlot) -> some View {
        let base = ZStack(alignment: .topLeading) {
            content(slot)

            #if DEBUG
            // Keep the absolute slot proof surface topmost in the accessibility
            // tree. Some hosted player controls replace a background element's
            // accessibility node, which made the video frame disappear from
            // XCUI even though the rendered frame remained visible.
            Rectangle()
                .fill(Color.white.opacity(0.001))
                .contentShape(Rectangle())
                .accessibilityElement()
                .accessibilityLabel(
                    appUILocalization.text(
                        "\(slot.kind.rawValue) absolute frame"
                    )
                )
                .accessibilityIdentifier(slot.kind.accessibilityIdentifier)
                .allowsHitTesting(false)
            #endif
        }
        .frame(width: slot.frame.width, height: slot.frame.height)
        .contentShape(Rectangle())
        .position(x: slot.frame.midX, y: slot.frame.midY)

        if slot.kind.clipsContentToFrame {
            base.clipped()
        } else {
            base
        }
    }
}

private extension EditorFrameKind {
    var clipsContentToFrame: Bool {
        switch self {
        case .touchpad:
            return false
        case .timelineStack, .subtitleEditor, .mainPlayback, .videoPlayer, .specialButtons, .zoomWidget:
            return true
        }
    }
}
