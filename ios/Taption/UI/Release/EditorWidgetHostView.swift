import SwiftUI

struct EditorWidgetHostView<Content: View>: View {
    let specs: [EditorWidgetSpec]
    /// A widget that owns a presented popup which reaches OUTSIDE its own
    /// frame draws above its neighbours for as long as that popup is up.
    /// Owner ("캔버스 메뉴 팝업이 하단 잘림"): on the phone the subtitle editor sits
    /// directly under the video widget and otherwise covers the Canvas card's
    /// lower half.
    let raisedKind: EditorWidgetKind?
    let content: (EditorWidgetSpec) -> Content

    init(
        specs: [EditorWidgetSpec],
        raisedKind: EditorWidgetKind? = nil,
        @ViewBuilder content: @escaping (EditorWidgetSpec) -> Content
    ) {
        self.specs = specs
        self.raisedKind = raisedKind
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
                    .zIndex(zIndex(for: spec.kind))
            }
        }
    }

    private func zIndex(for kind: EditorWidgetKind) -> Double {
        // Above the subtitle editor, still below the bottom menu band and the
        // keyboard edit bar, which own the canvas edges the card stops at.
        if let raisedKind, kind == raisedKind { return 39 }
        return switch kind {
        case .keyboardEditBar:
            50
        case .bottomMenu:
            40
        // Owner (07-29) 1-E: the subtitle editor's normal-mode marker preview
        // is pinned one point OUTSIDE the editor frame, so it lands over the
        // neighbouring video player widget. The two widget frames are adjacent
        // and never overlap, so lifting the editor by one step only decides
        // which side wins on that seam.
        case .subtitleEditor:
            31
        case .videoPlayer:
            30
        case .waveform:
            20
        case .subtitleSegments:
            10
        }
    }
}
