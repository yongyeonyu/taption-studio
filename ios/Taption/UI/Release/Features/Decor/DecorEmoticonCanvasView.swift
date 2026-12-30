import FinalierDecorKit
import TaptionCoreEngine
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
    let endX: (Int) -> CGFloat
    let trimClock: NLETrimClock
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
        rowWidth: CGFloat, pointsPerFrame: CGFloat, xForFrame: @escaping (Int) -> CGFloat,
        endX: ((Int) -> CGFloat)? = nil, trimClock: NLETrimClock = .identity
    ) {
        binding = environment.binding
        isEditable = environment.isEditable
        self.totalFrames = totalFrames
        self.framesPerSecond = framesPerSecond
        self.rowWidth = rowWidth
        self.pointsPerFrame = pointsPerFrame
        self.xForFrame = xForFrame
        self.endX = endX ?? xForFrame
        self.trimClock = trimClock
        _decor = ObservedObject(wrappedValue: environment.binding.decor)
    }

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }
    private func text(_ source: String) -> String { appUILocalization.text(source) }

    var body: some View {
        GeometryReader { proxy in
            let bars = DecorEmoticonCanvasLayout.bars(
                for: decor.presentedDocument, rowHeight: proxy.size.height, rowWidth: rowWidth,
                selectedID: decor.selectedItemID, xForFrame: xForFrame, endPosition: endX)
            ZStack(alignment: .topLeading) {
                // Keep the long zoomed strip as separate views, avoiding a
                // canvas bitmap as wide as the entire timeline.
                Group {
                    ForEach(bars) { bar in
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Self.baseColor(for: bar, palette: palette))
                            .frame(width: bar.rect.width, height: bar.rect.height)
                            .position(x: bar.rect.midX, y: bar.rect.midY)
                    }
                    ForEach(DecorEmoticonCanvasLayout.depthBands(for: bars)) { band in
                        if band.depth > 1 {
                            let x = xForFrame(band.frames.lowerBound)
                            let width = max(0, endX(band.frames.upperBound) - x)
                            Rectangle()
                                .fill(Self.depthGradient(level: band.level, palette: palette))
                                .overlay {
                                    Rectangle().strokeBorder(Self.seam(palette), lineWidth: 0.9)
                                }
                                .frame(width: width, height: max(1, proxy.size.height - 2))
                                .offset(x: x, y: 1)
                        }
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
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
        let arrowFill = isSelected ? palette.menuSelectionAccent : palette.surfaceRecessed
        let arrowStroke = isSelected ? palette.accentOnPrimary : palette.primaryText
        return shape
            .fill(Color.clear)
            .overlay(
                shape.strokeBorder(
                    isSelected ? palette.menuSelectionAccent : palette.chromeInk(0.24),
                    lineWidth: isSelected ? 2 : 0.75))
            .overlay {
                if bar.rect.width >= 18, bar.rect.height >= 11 {
                    Image(systemName: DecorEmoticonCanvasLayout.symbolName(for: bar.kind))
                        .font(.system(size: min(12, bar.rect.height - 4), weight: .semibold))
                        // The same bar can cross several depth colours. Keep the glyph
                        // on a small, opaque surface independent of the band below it.
                        .foregroundStyle(palette.primaryText)
                        .padding(.horizontal, 2)
                        .background(palette.surfaceRecessed, in: Capsule())
                        .accessibilityHidden(true)
                }
            }
            .overlay(alignment: .topLeading) {
                if let badge = DecorEmoticonCanvasLayout.penBadgeSymbolName(for: bar),
                   bar.rect.width >= 14, bar.rect.height >= 14 {
                    Image(systemName: badge)
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(palette.primaryText)
                        .padding(1)
                        .background(palette.surfaceRecessed, in: Circle())
                        .padding(2)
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

    private func isOmitted(_ x: CGFloat) -> Bool {
        guard !trimClock.isIdentity, pointsPerFrame > 0 else { return false }
        let position = Int(floor(x / pointsPerFrame))
        return trimClock.visual(trimClock.media(position)) != position
    }

    private func playbackTranslation(_ value: DragGesture.Value) -> CGFloat {
        guard !trimClock.isIdentity, pointsPerFrame > 0 else { return value.translation.width }
        let origin = Int((value.startLocation.x / pointsPerFrame).rounded())
        let current = Int((value.location.x / pointsPerFrame).rounded())
        return CGFloat(trimClock.media(current) - trimClock.media(origin)) * pointsPerFrame
    }

    private func selectBar(at point: CGPoint, bars: [DecorEmoticonCanvasLayout.Bar]) {
        guard !isOmitted(point.x) else { return }
        guard let hit = DecorEmoticonCanvasLayout.hit(at: point, bars: bars) else { return }
        let ids = DecorEmoticonCanvasLayout.itemsAt(x: point.x, bars: bars, xForFrame: xForFrame)
        if ids.count > 1 {
            let matches = Set(ids)
            overlap = Overlap(
                bars: bars.reversed().filter { matches.contains($0.id) },
                point: point
            )
        } else {
            decor.selectedItemID = ids.first ?? hit.id
        }
    }

    private func barGesture(bars: [DecorEmoticonCanvasLayout.Bar]) -> some Gesture {
        // A quick tap can finish before the drag's first change is observed.
        // Resolve the touch position directly, once, unless a drag took it.
        let tap = SpatialTapGesture(coordinateSpace: .local).onEnded { value in
            if drag?.didMove == true { decor.cancelPreview() }
            drag = nil
            selectBar(at: value.location, bars: bars)
        }
        return DragGesture(minimumDistance: DecorEmoticonCanvasLayout.tapSlop, coordinateSpace: .local)
            .onChanged { value in
                guard !isOmitted(value.startLocation.x) else { return }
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
                        origin, zone: hit.zone, translationX: playbackTranslation(value),
                        pointsPerFrame: pointsPerFrame, totalFrames: totalFrames))
            }
            .onEnded { value in
                let session = drag
                drag = nil
                guard let session, let hit = session.hit else { return }
                guard session.didMove, let origin = session.origin else {
                    selectBar(at: value.startLocation, bars: bars)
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
                    origin, zone: hit.zone, translationX: playbackTranslation(value),
                    pointsPerFrame: pointsPerFrame, totalFrames: totalFrames)
                binding.update(hit.id) { $0 = result }
            }
            .exclusively(before: tap)
    }

    /// A drag whose start differs from the session's, or that reports no
    /// movement yet, is a new gesture: the previous one was cancelled without
    /// an end. (Restarting a live drag that returns exactly to zero only
    /// re-reads the same item and hit.)
    static func startsNewDragSession(previousStart: CGPoint?, start: CGPoint, translation: CGSize) -> Bool {
        guard let previousStart else { return true }
        return previousStart != start || translation == .zero
    }

    private func overlapIcon(_ symbol: String, color: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(color)
            .frame(
                width: TaptionControlMetrics.minimumTouchTargetHeight,
                height: TaptionControlMetrics.minimumTouchTargetHeight)
            .contentShape(Rectangle())
    }

    private func overlapRow(
        _ item: DecorItem, bar: DecorEmoticonCanvasLayout.Bar, index: Int, selection: Overlap
    ) -> some View {
        let title = "\(index + 1). " + text(kindTitle(bar.kind))
        let range = timeRangeText(bar)
        let edit = {
            overlap = nil
            decor.selectedItemID = item.id
        }
        return HStack(spacing: 2) {
            Button(action: edit) {
                HStack(spacing: 6) {
                    if let image = DecorThumbnailCache.image(for: DecorTemplate(
                        id: selection.id.uuidString + item.id,
                        category: DecorLibraryStore.category, content: item.content
                    )) {
                        Image(uiImage: image)
                            .resizable().scaledToFit()
                            .frame(width: 52, height: 40)
                    } else {
                        Image(systemName: DecorEmoticonCanvasLayout.symbolName(for: bar.kind))
                            .frame(width: 52, height: 40)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 3) {
                            Text(verbatim: title).font(.subheadline.bold())
                            if item.isLocked { Image(systemName: "lock.fill") }
                            if decor.selectedItemID == item.id { Image(systemName: "checkmark") }
                        }
                        .font(.caption)
                        Text(range).font(.caption.monospacedDigit())
                            .foregroundStyle(palette.secondaryText)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("decor.overlap.\(index)")

            Button(action: edit) {
                overlapIcon("pencil", color: palette.menuSelectionAccent)
            }
            .accessibilityLabel(text(AppUIStrings.videoCanvasEditTitle) + ", " + title)
            .accessibilityValue(range)
            .accessibilityIdentifier("decor.overlap.edit.\(index)")
            .disabled(!isEditable)

            Button(role: .destructive) {
                guard isEditable,
                      let current = decor.document.items.first(where: { $0.id == item.id }),
                      !current.isLocked else { return }
                overlap = nil
                binding.remove(current.id)
            } label: {
                overlapIcon("trash", color: palette.destructiveAccent)
            }
            .accessibilityLabel(text(AppUIStrings.segmentSelectionActionDeleteTitle) + ", " + title)
            .accessibilityValue(range)
            .accessibilityIdentifier("decor.overlap.delete.\(index)")
            .disabled(!isEditable || item.isLocked)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 8)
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
                            overlapRow(item, bar: bar, index: index, selection: selection)
                        }
                    }
                }
            }
            .frame(height: min(270, CGFloat(selection.bars.count) * 54))
        }
        .padding(.vertical, 12)
        .frame(width: 288)
        .foregroundStyle(palette.primaryText)
        .background(palette.popupBackground)
        .accessibilityIdentifier("decor.overlap")
    }

    /// Keep the original kind hues for singles. Use a common opaque ramp for
    /// overlaps so reselecting a different layer cannot change the shade.
    static func baseColor(for bar: DecorEmoticonCanvasLayout.Bar, palette: EditorChromePalette) -> Color {
        let accent: Color = switch bar.kind {
        case .text, .bubble: palette.globalCanvasSubtitleAccent
        case .image: palette.menuSelectionAccent
        case .drawing: palette.globalCanvasClipAccent
        case .shape: palette.globalCanvasSilenceAccent
        }
        let strength = DecorEmoticonCanvasLayout.fillOpacity(for: bar.kind)
        return accent.mix(with: .white, by: 1 - strength * 0.64).opacity(bar.isHidden ? 0.3 : 1)
    }

    static func depthGradient(level: Int, palette: EditorChromePalette) -> LinearGradient {
        let accent = palette.menuSelectionAccent
        let tone = level == 2 ? accent : accent.mix(with: .black, by: Double(level - 2) * 0.22)
        return LinearGradient(
            colors: [tone.mix(with: .white, by: 0.08), tone.mix(with: .black, by: 0.08)],
            startPoint: .top, endPoint: .bottom)
    }

    static func seam(_ palette: EditorChromePalette) -> Color {
        palette.globalCanvasUsesLightAppearance ? palette.globalCanvasBackground : palette.chromeInk(0.86)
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
                context.fill(path, with: .color(DecorEmoticonCanvasView.baseColor(for: bar, palette: palette)))
            }
            for band in DecorEmoticonCanvasLayout.depthBands(for: bars) where band.depth > 1 {
                let left = DecorEmoticonCanvasLayout.x(
                    forFrame: band.frames.lowerBound, width: size.width, totalFrames: totalFrames)
                let right = DecorEmoticonCanvasLayout.x(
                    forFrame: band.frames.upperBound, width: size.width, totalFrames: totalFrames)
                let path = Path(CGRect(x: left, y: 1, width: max(0, right - left), height: max(1, size.height - 2)))
                context.fill(path, with: .style(DecorEmoticonCanvasView.depthGradient(level: band.level, palette: palette)))
                context.stroke(path, with: .color(DecorEmoticonCanvasView.seam(palette)), lineWidth: 0.5)
            }
            for bar in bars {
                let path = Path(roundedRect: bar.rect, cornerRadius: 2, style: .continuous)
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
/// menu is open. Back returns through the add menu to the subtitle list.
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
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.backward")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(palette.chromeInk(0.9))
                                .frame(width: TaptionControlMetrics.minimumTouchTargetHeight)
                            Text(appUILocalization.text(AppUIStrings.decorEmoticonCanvasTitle))
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(palette.chromeInk(0.92))
                        }
                        .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(appUILocalization.text(
                        panel == .edit
                            ? AppUIStrings.decorEmoticonCanvasBackToAddTitle
                            : AppUIStrings.decorEmoticonCanvasBackAccessibilityTitle))
                    .accessibilityIdentifier("button.emoticon_canvas.back")
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 6)
                ScrollView {
                    DecorTabView(binding: binding, panel: panel)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 16)
                }
                .id(panel)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(palette.panelBackground)
            // The timeline remains interactive beside this inspector. Treating
            // it as a modal alert blocks navigation back to the sticker bars.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("panel.emoticon_canvas.editor")
        }
    }
}
