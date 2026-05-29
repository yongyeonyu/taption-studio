import SwiftUI

struct EditorWidgetHostView<Content: View>: View {
    let specs: [EditorWidgetSpec]
    let content: (EditorWidgetSpec) -> Content

    init(
        specs: [EditorWidgetSpec],
        @ViewBuilder content: @escaping (EditorWidgetSpec) -> Content
    ) {
        self.specs = specs
        self.content = content
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(specs) { spec in
                content(spec)
                    .frame(width: spec.frame.width, height: spec.frame.height)
                    .position(x: spec.frame.midX, y: spec.frame.midY)
                    .opacity(spec.opacity)
                    .allowsHitTesting(spec.allowsHitTesting)
                    .accessibilityHidden(spec.accessibilityHidden)
            }
        }
    }
}
