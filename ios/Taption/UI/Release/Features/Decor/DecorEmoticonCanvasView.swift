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

/// The bars of the emoticon row, drawn in the zoomed timeline's content
/// coordinates (EMOSEG1213: one row under the subtitle segments). Every
/// sticker, speech bubble and handwriting has a bar; items that overlap in
/// time overlap in the row, the one in front drawn last. Tap a bar to select
/// it; drag its body to move it in time and an end to change its length. A
/// drag is shown every input frame and committed once, as one Undo step, on
/// release. Only the bars take touches: the empty row passes them on to the
/// timeline underneath (pan, pinch).
struct DecorEmoticonCanvasView: View {
    let binding: DecorTabBinding
    let isEditable: Bool
    let totalFrames: Int
    let framesPerSecond: Double
    /// Width of the content the bars are laid out in.
    let rowWidth: CGFloat
    /// Width of one frame in that content.
    let pointsPerFrame: CGFloat
    let xForFrame: (Int) -> CGFloat
    @ObservedObject private var decor: DecorCoordinator
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @State private var drag: DragSession?
    @State private var overlap: Overlap?

    private struct Overlap: Identifiable {
        let id = UUID()
        let bars: [DecorEmoticonCanvasLayout.Bar]
        let point: CGPoint
    }

    private struct DragSession {
        let startLocation: CGPoint
        let hit: DecorEmoticonCanvasLayout.Hit?
        let origin: DecorItem?
        var didMove = false
    }

    init(
        environment: DecorEmoticonCanvasEnvironment, totalFrames: Int, framesPerSecond: Double,
        rowWidth: CGFloat, pointsPerFrame: CGFloat, xForFrame: @escaping (Int) -> CGFloat
    ) {
        binding = environment.binding
        isEditable = environment.isEditable
        self.totalFrames = totalFrames
        self.framesPerSecond = framesPerSecond
        self.rowWidth = rowWidth
        self.pointsPerFrame = pointsPerFrame
        self.xForFrame = xForFrame
        _decor = ObservedObject(wrappedValue: environment.binding.decor)
    }

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }
    private func text(_ source: String) -> String { appUILocalization.text(source) }

    var body: some View {
        GeometryReader { proxy in
            let bars = DecorEmoticonCanvasLayout.bars(
                for: decor.presentedDocument, rowHeight: proxy.size.height, rowWidth: rowWidth,
                selectedID: decor.selectedItemID, xForFrame: xForFrame)
            ZStack(alignment: .topLeading) {
                ForEach(Array(bars.enumerated()), id: \.element.id) { index, bar in
                    barView(bar, index: index)
                }
            }
            .coordinateSpace(name: "emoticon_canvas_row")
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .contentShape(DecorEmoticonBarHitShape(rects: bars.map(Self.hitRect(for:))))
            .gesture(barGesture(bars: bars))
            .popover(
                item: $overlap,
                attachmentAnchor: .point(UnitPoint(
                    x: (overlap?.point.x ?? 0) / max(1, proxy.size.width),
                    y: 0.5
                ))
            ) { selection in
                overlapMenu(selection)
                    .presentationCompactAdaptation(.popover)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(text(AppUIStrings.decorEmoticonCanvasTitle))
        .accessibilityIdentifier("panel.emoticon_canvas")
        .onDisappear { decor.cancelPreview() }
    }

    /// Where a touch reaches a bar: a thin bar as wide as a touch target.
    static func hitRect(for bar: DecorEmoticonCanvasLayout.Bar) -> CGRect {
        let reach = max(0, (DecorEmoticonCanvasLayout.minimumHitWidth - bar.rect.width) / 2)
        return bar.rect.insetBy(dx: -reach, dy: -bar.rect.minY)
    }

    private func barView(_ bar: DecorEmoticonCanvasLayout.Bar, index: Int) -> some View {
        let isSelected = bar.id == decor.selectedItemID
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        let showsTrimHandles = DecorEmoticonCanvasLayout.showsTrimHandles(for: bar)
        let arrowSize = DecorEmoticonCanvasLayout.trimArrowSize(for: bar.rect.height)
        let extensionWidth = max(0, (DecorEmoticonCanvasLayout.minimumHitWidth - bar.rect.width) / 2)
        let arrowFill = isSelected
            ? palette.menuSelectionAccent
            : palette.globalCanvasBackground.opacity(0.88)
        let arrowStroke = isSelected
            ? palette.globalCanvasBackground
            : palette.chromeInk(0.55)
        return shape
            .fill(color(for: bar.kind).opacity(bar.isHidden ? 0.3 : 1))
            .overlay(
                shape.strokeBorder(
                    isSelected ? palette.menuSelectionAccent : palette.chromeInk(0.24),
                    lineWidth: isSelected ? 2 : 0.75))
            .overlay {
                if bar.rect.width >= 18, bar.rect.height >= 11 {
                    Image(systemName: DecorEmoticonCanvasLayout.symbolName(for: bar.kind))
                        .font(.system(size: min(12, bar.rect.height - 4), weight: .semibold))
                        .foregroundStyle(palette.globalCanvasBackground)
                        .accessibilityHidden(true)
                }
            }
            .overlay(alignment: .topLeading) {
                if let badge = DecorEmoticonCanvasLayout.penBadgeSymbolName(for: bar),
                   bar.rect.width >= 14, bar.rect.height >= 14 {
                    Image(systemName: badge)
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(palette.globalCanvasBackground)
                        .padding(3)
                        .accessibilityHidden(true)
                }
            }
            .overlay(alignment: .leading) {
                if showsTrimHandles {
                    DecorEmoticonBoundaryArrowShape(edge: .start, hugsMinX: true)
                        .fill(arrowFill)
                        .overlay(
                            DecorEmoticonBoundaryArrowShape(edge: .start, hugsMinX: true)
                                .stroke(arrowStroke, style: StrokeStyle(
                                    lineWidth: SubtitleSegmentVisualContract.boundaryHandleStrokeWidth,
                                    lineCap: .round,
                                    lineJoin: .round
                                ))
                        )
                        .frame(width: arrowSize.width, height: arrowSize.height)
                        .offset(x: 2 - extensionWidth)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .overlay(alignment: .trailing) {
                if showsTrimHandles {
                    DecorEmoticonBoundaryArrowShape(edge: .end, hugsMinX: false)
                        .fill(arrowFill)
                        .overlay(
                            DecorEmoticonBoundaryArrowShape(edge: .end, hugsMinX: false)
                                .stroke(arrowStroke, style: StrokeStyle(
                                    lineWidth: SubtitleSegmentVisualContract.boundaryHandleStrokeWidth,
                                    lineCap: .round,
                                    lineJoin: .round
                                ))
                        )
                        .frame(width: arrowSize.width, height: arrowSize.height)
                        .offset(x: extensionWidth - 2)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: bar.rect.width, height: bar.rect.height)
            .background(
                GeometryReader { barProxy in
                    Color.clear.preference(
                        key: DecorEmoticonBarFramePreferenceKey.self,
                        value: [bar.id: barProxy.frame(in: .named("emoticon_canvas_row"))]
                    )
                }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text(kindTitle(bar.kind)))
            .accessibilityValue(timeRangeText(bar))
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { decor.selectedItemID = bar.id }
            .accessibilityIdentifier("bar.emoticon_canvas.\(index)")
            // EMOBAR1215: place the bar via layout padding (not .offset or .position)
            // so the accessibility-owning frame stays at the bar's exact drawn rect
            // instead of unshifted at x=0 or expanded to the whole row.
            .padding(.leading, bar.rect.minX)
            .padding(.top, bar.rect.minY)
    }

    private func barGesture(bars: [DecorEmoticonCanvasLayout.Bar]) -> some Gesture {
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
                        pointsPerFrame: pointsPerFrame, totalFrames: totalFrames))
            }
            .onEnded { value in
                let session = drag
                drag = nil
                guard let hit = session?.hit else { return }
                guard session?.didMove == true, let origin = session?.origin else {
                    let ids = DecorEmoticonCanvasLayout.itemsAt(
                        x: value.startLocation.x, bars: bars, xForFrame: xForFrame
                    )
                    if ids.count > 1 {
                        let matches = Set(ids)
                        overlap = Overlap(
                            bars: bars.reversed().filter { matches.contains($0.id) },
                            point: value.startLocation
                        )
                    } else {
                        decor.selectedItemID = ids.first ?? hit.id
                    }
                    return
                }
                // REV389: editing may have been locked (an export started)
                // while the finger was down; drop the preview, commit nothing.
                guard isEditable, origin.isLocked == false, origin.attachment == nil,
                      decor.document.items.first(where: { $0.id == hit.id }) == origin else {
                    decor.cancelPreview()
                    return
                }
                let result = DecorEmoticonCanvasLayout.dragged(
                    origin, zone: hit.zone, translationX: value.translation.width,
                    pointsPerFrame: pointsPerFrame, totalFrames: totalFrames)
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

    private func overlapMenu(_ selection: Overlap) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text(AppUIStrings.decorOverlapPickerTitle))
                .font(.headline)
                .padding(.horizontal, 12)
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(selection.bars.enumerated()), id: \.element.id) { index, bar in
                        if let item = decor.document.items.first(where: { $0.id == bar.id }) {
                            Button {
                                overlap = nil
                                decor.selectedItemID = item.id
                            } label: {
                                HStack(spacing: 8) {
                                    if let image = DecorThumbnailCache.image(for: DecorTemplate(
                                        id: selection.id.uuidString + item.id,
                                        category: DecorLibraryStore.category, content: item.content
                                    )) {
                                        Image(uiImage: image)
                                            .resizable().scaledToFit()
                                            .frame(width: 64, height: 40)
                                    } else {
                                        Image(systemName: DecorEmoticonCanvasLayout.symbolName(for: bar.kind))
                                            .frame(width: 64, height: 40)
                                    }
                                    VStack(alignment: .leading) {
                                        Text(verbatim: "\(index + 1). " + text(kindTitle(bar.kind)))
                                            .font(.subheadline.bold())
                                        Text(timeRangeText(bar)).font(.caption.monospacedDigit())
                                            .foregroundStyle(palette.secondaryText)
                                    }
                                    Spacer()
                                    if bar.isLocked { Image(systemName: "lock.fill") }
                                    if decor.selectedItemID == item.id { Image(systemName: "checkmark") }
                                }
                                .padding(.horizontal, 12)
                                .frame(minHeight: 52)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("decor.overlap.\(index)")
                        }
                    }
                }
            }
            .frame(height: min(270, CGFloat(selection.bars.count) * 54))
        }
        .padding(.vertical, 12)
        .frame(width: 288)
        .foregroundStyle(palette.primaryText)
        .background(palette.globalCanvasBackground)
        .accessibilityIdentifier("decor.overlap")
    }

    private func color(for kind: DecorEmoticonCanvasLayout.Kind) -> Color {
        Self.color(for: kind, palette: palette)
    }

    /// Kinds differ in brightness as well as hue, and carry a small picture.
    static func color(for kind: DecorEmoticonCanvasLayout.Kind, palette: EditorChromePalette) -> Color {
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

/// EMOBAR1215: reports each bar's actual layout frame in the row coordinate
/// space (attached to the accessibility-owning view) for geometry verification.
struct DecorEmoticonBarFramePreferenceKey: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]

    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

/// The touch area of the bars only, so the empty row stays the timeline's.
struct DecorEmoticonBarHitShape: Shape {
    let rects: [CGRect]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for hitRect in rects { path.addRect(hitRect) }
        return path
    }
}

/// EMOHW1226: reuses the exact subtitle-segment boundary arrow geometry.
private struct DecorEmoticonBoundaryArrowShape: Shape {
    let edge: SubtitleBoundaryEdge
    let hugsMinX: Bool

    func path(in rect: CGRect) -> Path {
        Path(SubtitleSegmentVisualContract.boundaryHandlePath(edge: edge, hugsMinX: hugsMinX, in: rect))
    }
}

/// The add button at the trailing end of the emoticon row (EMOCNV1209 item 4).
struct DecorEmoticonAddButton: View {
    let environment: DecorEmoticonCanvasEnvironment
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        let palette = editorInterfaceSettings.palette
        Button {
            environment.binding.decor.isAddMenuPresented = true
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(palette.chromeInk(0.92))
                .frame(width: 32, height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(palette.panelBackground.opacity(0.92))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(palette.chromeInk(0.18), lineWidth: 0.75)
                        )
                )
                .frame(
                    width: TaptionControlMetrics.minimumTouchTargetHeight,
                    height: TaptionControlMetrics.minimumTouchTargetHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!environment.isEditable)
        .accessibilityLabel(appUILocalization.text(AppUIStrings.decorEmoticonCanvasAddAccessibilityTitle))
        .accessibilityIdentifier("button.emoticon_canvas.add")
    }
}

/// EMOSEG1213: the emoticon lane inside the global canvas box: the same bars
/// on the whole-video axis, thin and read-only (the box stays one scrub
/// surface, like its silence and subtitle lanes).
struct DecorEmoticonOverviewLaneView: View {
    let totalFrames: Int
    @ObservedObject private var decor: DecorCoordinator
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    /// Items on the lane, for the panel's accessibility sentinel.
    static func itemCount(_ environment: DecorEmoticonCanvasEnvironment?) -> Int {
        environment?.binding.decor.presentedDocument.items.count ?? 0
    }

    init(environment: DecorEmoticonCanvasEnvironment, totalFrames: Int) {
        self.totalFrames = totalFrames
        _decor = ObservedObject(wrappedValue: environment.binding.decor)
    }

    var body: some View {
        let palette = editorInterfaceSettings.palette
        let document = decor.presentedDocument
        let selectedID = decor.selectedItemID
        Canvas { context, size in
            let bars = DecorEmoticonCanvasLayout.bars(
                for: document, size: size, totalFrames: totalFrames, selectedID: selectedID)
            for bar in bars {
                let path = Path(roundedRect: bar.rect, cornerRadius: 2, style: .continuous)
                context.fill(
                    path,
                    with: .color(
                        DecorEmoticonCanvasView.color(for: bar.kind, palette: palette)
                            .opacity(bar.isHidden ? 0.3 : 1)))
                context.stroke(
                    path,
                    with: .color(bar.id == selectedID ? palette.chromeInk(0.95) : palette.chromeInk(0.28)),
                    lineWidth: bar.id == selectedID ? 1.5 : 0.5)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
