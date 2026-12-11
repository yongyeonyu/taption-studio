import FinalierDecorKit
import SwiftUI

/// What the Emoticon Canvas row needs from the editor (EMOCNV1209).
struct DecorEmoticonCanvasEnvironment {
    let binding: DecorTabBinding
    /// False while the document may not change, for example during an export.
    let isEditable: Bool
}

private struct DecorEmoticonCanvasEnvironmentKey: EnvironmentKey {
    static let defaultValue: DecorEmoticonCanvasEnvironment? = nil
}

extension EnvironmentValues {
    /// Set by the editor on the timeline panel; nil keeps the row empty.
    var decorEmoticonCanvas: DecorEmoticonCanvasEnvironment? {
        get { self[DecorEmoticonCanvasEnvironmentKey.self] }
        set { self[DecorEmoticonCanvasEnvironmentKey.self] = newValue }
    }
}

/// The Emoticon Canvas: one row under the global canvas with a bar for every
/// sticker, speech bubble and handwriting, on the same time axis as the bars
/// above it. Tap a bar to select it; drag its body to move it in time and an
/// end to change its length. A drag is shown every input frame and committed
/// once, as one Undo step, on release.
struct DecorEmoticonCanvasView: View {
    let binding: DecorTabBinding
    let isEditable: Bool
    let totalFrames: Int
    let framesPerSecond: Double
    @ObservedObject private var decor: DecorCoordinator
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @State private var drag: DragSession?

    private struct DragSession {
        let startLocation: CGPoint
        let hit: DecorEmoticonCanvasLayout.Hit?
        let origin: DecorItem?
        var didMove = false
    }

    init(environment: DecorEmoticonCanvasEnvironment, totalFrames: Int, framesPerSecond: Double) {
        binding = environment.binding
        isEditable = environment.isEditable
        self.totalFrames = totalFrames
        self.framesPerSecond = framesPerSecond
        _decor = ObservedObject(wrappedValue: environment.binding.decor)
    }

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }
    private func text(_ source: String) -> String { appUILocalization.text(source) }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let bars = DecorEmoticonCanvasLayout.bars(
                for: decor.presentedDocument, size: size, totalFrames: totalFrames)
            ZStack(alignment: .topLeading) {
                palette.globalCanvasBackground
                ForEach(Array(bars.enumerated()), id: \.element.id) { index, bar in
                    barView(bar, index: index)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .contentShape(Rectangle())
            .gesture(barGesture(bars: bars, width: size.width))
        }
        .overlay(alignment: .trailing) { addButton }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(text(AppUIStrings.decorEmoticonCanvasTitle))
        .accessibilityIdentifier("panel.emoticon_canvas")
        .onDisappear { decor.cancelPreview() }
    }

    private func barView(_ bar: DecorEmoticonCanvasLayout.Bar, index: Int) -> some View {
        let isSelected = bar.id == decor.selectedItemID
        let shape = RoundedRectangle(cornerRadius: 3, style: .continuous)
        return shape
            .fill(color(for: bar.kind).opacity(bar.isHidden ? 0.3 : 1))
            .overlay(
                shape.strokeBorder(
                    isSelected ? palette.chromeInk(0.95) : palette.chromeInk(0.28),
                    lineWidth: isSelected ? 2 : 1))
            .overlay {
                if bar.rect.width >= 18, bar.rect.height >= 11 {
                    Image(systemName: DecorEmoticonCanvasLayout.symbolName(for: bar.kind))
                        .font(.system(size: min(11, bar.rect.height - 3), weight: .bold))
                        .foregroundStyle(palette.globalCanvasBackground)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: bar.rect.width, height: bar.rect.height)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text(kindTitle(bar.kind)))
            .accessibilityValue(timeRangeText(bar))
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { decor.selectedItemID = bar.id }
            .accessibilityIdentifier("bar.emoticon_canvas.\(index)")
            .offset(x: bar.rect.minX, y: bar.rect.minY)
    }

    private var addButton: some View {
        Button {
            decor.isAddMenuPresented = true
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(palette.chromeInk(0.9))
                .frame(
                    width: TaptionControlMetrics.minimumTouchTargetHeight,
                    height: TaptionControlMetrics.minimumTouchTargetHeight)
                .background(palette.panelBackground.opacity(0.88))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEditable)
        .accessibilityLabel(text(AppUIStrings.decorEmoticonCanvasAddAccessibilityTitle))
        .accessibilityIdentifier("button.emoticon_canvas.add")
    }

    private func barGesture(bars: [DecorEmoticonCanvasLayout.Bar], width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                if Self.startsNewDragSession(
                    previousStart: drag?.startLocation, start: value.startLocation,
                    translation: value.translation) {
                    // REV389: a cancelled gesture never reaches onEnded, so its
                    // session (and any preview it drew) is stale here.
                    if drag?.didMove == true { decor.cancelPreview() }
                    let hit = DecorEmoticonCanvasLayout.hit(at: value.startLocation, bars: bars)
                    drag = DragSession(
                        startLocation: value.startLocation,
                        hit: hit,
                        origin: hit.flatMap { hit in decor.document.items.first { $0.id == hit.id } })
                }
                guard isEditable, var session = drag, let hit = session.hit, let origin = session.origin
                else { return }
                if !session.didMove {
                    guard abs(value.translation.width) >= DecorEmoticonCanvasLayout.tapSlop else { return }
                    session.didMove = true
                    drag = session
                    if decor.selectedItemID != hit.id { decor.selectedItemID = hit.id }
                }
                decor.preview(
                    DecorEmoticonCanvasLayout.dragged(
                        origin, zone: hit.zone, translationX: value.translation.width,
                        width: width, totalFrames: totalFrames))
            }
            .onEnded { value in
                let session = drag
                drag = nil
                guard let hit = session?.hit else { return }
                guard session?.didMove == true, let origin = session?.origin else {
                    decor.selectedItemID = hit.id
                    return
                }
                // REV389: editing may have been locked (an export started)
                // while the finger was down; drop the preview, commit nothing.
                guard isEditable else {
                    decor.cancelPreview()
                    return
                }
                let result = DecorEmoticonCanvasLayout.dragged(
                    origin, zone: hit.zone, translationX: value.translation.width,
                    width: width, totalFrames: totalFrames)
                binding.update(hit.id) { $0 = result }
            }
    }

    /// A drag whose start differs from the session's, or that reports no
    /// movement yet, is a new gesture: the previous one was cancelled without
    /// an end. (Restarting a live drag that returns exactly to zero only
    /// re-reads the same item and hit.)
    static func startsNewDragSession(previousStart: CGPoint?, start: CGPoint, translation: CGSize) -> Bool {
        guard let previousStart else { return true }
        return previousStart != start || translation == .zero
    }

    /// Kinds differ in brightness as well as hue, and carry a small picture.
    private func color(for kind: DecorEmoticonCanvasLayout.Kind) -> Color {
        let opacity = DecorEmoticonCanvasLayout.fillOpacity(for: kind)
        switch kind {
        case .text, .bubble: return palette.globalCanvasSubtitleAccent.opacity(opacity)
        case .image: return palette.menuSelectionAccent.opacity(opacity)
        case .drawing: return palette.globalCanvasClipAccent.opacity(opacity)
        case .shape: return palette.globalCanvasSilenceAccent.opacity(opacity)
        }
    }

    private func kindTitle(_ kind: DecorEmoticonCanvasLayout.Kind) -> String {
        switch kind {
        case .text: return AppUIStrings.decorEmoticonCanvasTextKindTitle
        case .bubble: return AppUIStrings.decorEmoticonCanvasBubbleKindTitle
        case .image: return AppUIStrings.decorEmoticonCanvasStickerKindTitle
        case .drawing: return AppUIStrings.decorHandwritingTitle
        case .shape: return AppUIStrings.decorEmoticonCanvasShapeKindTitle
        }
    }

    private func timeRangeText(_ bar: DecorEmoticonCanvasLayout.Bar) -> String {
        "\(DecorEmoticonCanvasLayout.clockText(frame: bar.startFrame, framesPerSecond: framesPerSecond))"
            + " – "
            + "\(DecorEmoticonCanvasLayout.clockText(frame: bar.endFrameExclusive, framesPerSecond: framesPerSecond))"
    }
}

/// Shown where the subtitle editor is while a sticker is selected or the add
/// menu is open. The back button returns to the subtitle list.
struct DecorEditorPanelOverlay: View {
    let binding: DecorTabBinding
    @ObservedObject private var decor: DecorCoordinator
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    init(binding: DecorTabBinding) {
        self.binding = binding
        _decor = ObservedObject(wrappedValue: binding.decor)
    }

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    var body: some View {
        if let panel = decor.editorPanel {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    Button {
                        decor.closeEditorPanel()
                    } label: {
                        Image(systemName: "chevron.backward")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(palette.chromeInk(0.9))
                            .frame(
                                width: TaptionControlMetrics.minimumTouchTargetHeight,
                                height: TaptionControlMetrics.minimumTouchTargetHeight)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(
                        appUILocalization.text(AppUIStrings.decorEmoticonCanvasBackAccessibilityTitle))
                    .accessibilityIdentifier("button.emoticon_canvas.back")
                    Text(appUILocalization.text(AppUIStrings.decorEmoticonCanvasTitle))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(palette.chromeInk(0.92))
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 6)
                ScrollView {
                    DecorTabView(binding: binding, panel: panel)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 16)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(palette.panelBackground)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .accessibilityIdentifier("panel.emoticon_canvas.editor")
        }
    }
}
