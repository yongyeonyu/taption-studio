import CoreGraphics
import FinalierDecorKit
import Foundation

/// EMOCNV1209 pure rules of the Emoticon Canvas: where an item's bar is
/// drawn, what a touch lands on and what a drag does.
///
/// EMOSEG1213 (owner 2026-12-13): every item sits in ONE row. Items that
/// overlap in time are drawn on top of each other in stacking order (larger
/// `layer` in front, then document order; the selected item on top), and a
/// drag picks the front-most bar. Taps list every item at that frame. The same bars are drawn
/// twice: in the zoomed emoticon row under the subtitle segments (the zoomed
/// timeline's frame-to-x mapping) and as a thin lane inside the global
/// canvas box (`SubtitleGlobalCanvasFrameGeometry.unitPosition`). Values in,
/// values out.
nonisolated enum DecorEmoticonCanvasLayout {
    /// A bar never becomes too thin to see on a long video.
    static let minimumBarWidth: CGFloat = 3
    /// A touch reaches a thin bar as if it were this wide.
    static let minimumHitWidth: CGFloat = 44
    /// Width of the trim zone at each end of a bar.
    static let edgeZoneWidth: CGFloat = 16
    /// Narrow bars gain outside trim handles once selected.
    static let minimumWidthForEdgeZones: CGFloat = 44
    /// EMOHW1226: left/right trim arrow handles appear on every trimmable bar.
    static func showsTrimHandles(for bar: Bar) -> Bool {
        bar.canChangeTime && (bar.isSelected || bar.rect.width >= minimumWidthForEdgeZones)
    }

    static func trimArrowSize(for rowHeight: CGFloat) -> CGSize {
        let height = min(22, max(12, rowHeight * 0.56))
        return CGSize(width: 14, height: height)
    }
    /// A touch that travels less than this is a tap.
    static let tapSlop: CGFloat = 6

    /// What an item is, for the bar's brightness and small picture.
    enum Kind: String, Equatable, Sendable, CaseIterable {
        case text, bubble, image, drawing, shape
    }

    struct Bar: Equatable, Identifiable, Sendable {
        let id: String
        let kind: Kind
        let rect: CGRect
        let startFrame: Int
        let endFrameExclusive: Int
        let isLocked: Bool
        let isHidden: Bool
        let isAttached: Bool
        var isSelected = false

        /// Locked items and items that follow a subtitle stay where they are.
        var canChangeTime: Bool { !isLocked && !isAttached }
    }

    struct DepthBand: Equatable, Identifiable {
        let frames: Range<Int>
        let depth: Int
        var id: Int { frames.lowerBound }
        var level: Int { min(5, depth) }
    }

    /// Count visible layers in frame space, independent of z order, touch
    /// padding and minimum display width. Keep a seam when two items swap
    /// at the same frame even though the net change in depth is zero.
    static func depthBands(for bars: [Bar]) -> [DepthBand] {
        var changes: [Int: Int] = [:]
        for bar in bars where !bar.isHidden && bar.startFrame < bar.endFrameExclusive {
            changes[bar.startFrame, default: 0] += 1
            changes[bar.endFrameExclusive, default: 0] -= 1
        }
        var bands: [DepthBand] = []
        var depth = 0
        var start = 0
        for frame in changes.keys.sorted() {
            if depth > 0 { bands.append(DepthBand(frames: start..<frame, depth: depth)) }
            depth += changes[frame, default: 0]
            start = frame
        }
        return bands
    }

    enum Zone: Equatable, Sendable { case body, start, end }

    struct Hit: Equatable, Sendable {
        let id: String
        let zone: Zone
    }

    static func kind(of content: DecorContent) -> Kind {
        switch content {
        case .text(let sticker):
            switch sticker.backdrop?.shape {
            case .bubbleRound?, .bubbleSquare?, .bubbleThought?, .bubbleShout?: return .bubble
            default: return .text
            }
        case .image: return .image
        case .drawing: return .drawing
        case .shape: return .shape
        }
    }

    /// Indices of `items` from back to front: smaller `layer` first, then
    /// document order (a later item is in front), the selected item last.
    static func drawOrder(of items: [DecorItem], selectedID: String? = nil) -> [Int] {
        items.indices.sorted { lhs, rhs in
            let lhsSelected = items[lhs].id == selectedID
            let rhsSelected = items[rhs].id == selectedID
            if lhsSelected != rhsSelected { return rhsSelected }
            if items[lhs].layer != items[rhs].layer { return items[lhs].layer < items[rhs].layer }
            return lhs < rhs
        }
    }

    static func x(forFrame frame: Int, width: CGFloat, totalFrames: Int) -> CGFloat {
        width * CGFloat(SubtitleGlobalCanvasFrameGeometry.unitPosition(forFrame: frame, totalFrames: totalFrames))
    }

    /// The bars of a document in the global canvas's emoticon lane of `size`,
    /// back to front.
    static func bars(
        for document: DecorDocument, size: CGSize, totalFrames: Int, selectedID: String? = nil
    ) -> [Bar] {
        guard size.width > 0, size.height > 0, totalFrames > 0 else { return [] }
        return bars(
            for: document, rowHeight: size.height, rowWidth: size.width, selectedID: selectedID,
            xForFrame: { x(forFrame: $0, width: size.width, totalFrames: totalFrames) })
    }

    /// The bars of a document in one row `rowHeight` tall, back to front,
    /// with any frame-to-x mapping (the zoomed timeline's or the global
    /// canvas's). Every bar spans the row's full height: overlapping items
    /// overlap on screen.
    static func bars(
        for document: DecorDocument, rowHeight: CGFloat, rowWidth: CGFloat, selectedID: String? = nil,
        xForFrame: (Int) -> CGFloat, endPosition: ((Int) -> CGFloat)? = nil
    ) -> [Bar] {
        guard rowHeight > 0, rowWidth > 0 else { return [] }
        // Time, lock and attachment come from the kit's timeline contract
        // (`DecorLayerBar`); only the picture kind is read from the content.
        let layerBars = DecorTimeline.bars(for: document)
        guard layerBars.count == document.items.count else { return [] }
        return drawOrder(of: document.items, selectedID: selectedID).map { index in
            let item = document.items[index]
            let layerBar = layerBars[index]
            let startX = xForFrame(layerBar.startFrame)
            let endX = endPosition?(layerBar.endFrameExclusive) ?? xForFrame(layerBar.endFrameExclusive)
            let width = max(minimumBarWidth, endX - startX)
            let originX = min(startX, max(0, rowWidth - width))
            return Bar(
                id: layerBar.id,
                kind: kind(of: item.content),
                rect: CGRect(x: originX, y: 1, width: width, height: max(1, rowHeight - 2)),
                startFrame: layerBar.startFrame,
                endFrameExclusive: layerBar.endFrameExclusive,
                isLocked: layerBar.isLocked,
                isHidden: layerBar.isHidden,
                isAttached: layerBar.isAttached,
                isSelected: item.id == selectedID
            )
        }
    }

    /// Tap choices use the true half-open time span. Neither a widened
    /// touch target nor the three-point minimum drawing creates an overlap.
    static func itemsAt(x: CGFloat, bars: [Bar], xForFrame: (Int) -> CGFloat) -> [String] {
        bars.reversed().compactMap { bar in
            x >= xForFrame(bar.startFrame) && x < xForFrame(bar.endFrameExclusive) ? bar.id : nil
        }
    }

    /// The bar a touch lands on, from `bars` in back-to-front order. A bar
    /// under the finger wins, the front-most when several overlap; otherwise
    /// the nearest bar whose widened reach covers the touch.
    static func hit(at point: CGPoint, bars: [Bar]) -> Hit? {
        var best: (bar: Bar, distance: CGFloat)?
        for bar in bars {
            let reach = max(0, (minimumHitWidth - bar.rect.width) / 2)
            guard point.x >= bar.rect.minX - reach, point.x <= bar.rect.maxX + reach else { continue }
            if bar.isSelected && showsTrimHandles(for: bar) {
                return Hit(id: bar.id, zone: zone(atX: point.x, in: bar))
            }
            let dx = max(0, max(bar.rect.minX - point.x, point.x - bar.rect.maxX))
            let dy = max(0, max(bar.rect.minY - point.y, point.y - bar.rect.maxY))
            let distance = dx + dy
            // Later bars win a tie: they are drawn in front.
            if distance <= (best?.distance ?? .infinity) { best = (bar, distance) }
        }
        guard let bar = best?.bar else { return nil }
        return Hit(id: bar.id, zone: zone(atX: point.x, in: bar))
    }

    static func zone(atX x: CGFloat, in bar: Bar) -> Zone {
        guard showsTrimHandles(for: bar) else { return .body }
        let reach = max(0, (minimumHitWidth - bar.rect.width) / 2)
        if x <= bar.rect.minX - reach + edgeZoneWidth { return .start }
        if x >= bar.rect.maxX + reach - edgeZoneWidth { return .end }
        return .body
    }

    /// The item after a drag on the zoomed row, where one frame is
    /// `pointsPerFrame` wide.
    static func dragged(
        _ item: DecorItem, zone: Zone, translationX: CGFloat, pointsPerFrame: CGFloat, totalFrames: Int
    ) -> DecorItem {
        guard pointsPerFrame > 0 else { return item }
        return dragged(
            item, zone: zone, translationX: translationX,
            width: pointsPerFrame * CGFloat(totalFrames), totalFrames: totalFrames)
    }

    /// Frames a horizontal drag of `translationX` covers in a row `width` wide.
    static func frameDelta(translationX: CGFloat, width: CGFloat, totalFrames: Int) -> Int {
        guard width > 0, totalFrames > 0 else { return 0 }
        return Int((Double(translationX) / Double(width) * Double(totalFrames)).rounded())
    }

    /// The item as it is while (and after) a drag that began on `zone`. The
    /// body moves the item and keeps its length; an end trims that end.
    static func dragged(
        _ item: DecorItem, zone: Zone, translationX: CGFloat, width: CGFloat, totalFrames: Int
    ) -> DecorItem {
        guard !item.isLocked, item.attachment == nil, totalFrames > 0 else { return item }
        let delta = frameDelta(translationX: translationX, width: width, totalFrames: totalFrames)
        guard delta != 0 else { return item }
        switch zone {
        case .body:
            return DecorTimeline.moved(item, toStartFrame: item.startFrame + delta, totalFrames: totalFrames)
        case .start:
            return DecorTimeline.trimmed(item, startFrame: item.startFrame + delta, totalFrames: totalFrames)
        case .end:
            return DecorTimeline.trimmed(
                item, endFrameExclusive: item.endFrameExclusive + delta, totalFrames: totalFrames)
        }
    }

    /// A small picture per kind, so kinds are told apart without color.
    static func symbolName(for kind: Kind) -> String {
        switch kind {
        case .text: return "textformat"
        case .bubble: return "bubble.left.fill"
        case .image: return "face.smiling"
        case .drawing: return "scribble"
        case .shape: return "star.fill"
        }
    }

    /// HWDONE1213: icon-only pen badge on handwriting bars of the emoticon row.
    static func penBadgeSymbolName(for bar: Bar) -> String? {
        bar.kind == .drawing ? "pencil.tip" : nil
    }

    /// Brightness per kind: two kinds never share both hue and brightness.
    static func fillOpacity(for kind: Kind) -> Double {
        switch kind {
        case .text: return 0.95
        case .bubble: return 0.6
        case .image: return 0.9
        case .drawing: return 0.8
        case .shape: return 0.7
        }
    }

    /// Minutes and seconds of a frame, for VoiceOver.
    static func clockText(frame: Int, framesPerSecond: Double) -> String {
        let seconds = Int((Double(max(0, frame)) / max(1, framesPerSecond)).rounded(.down))
        let minutes = seconds / 60
        let rest = seconds % 60
        return "\(minutes):\(rest < 10 ? "0" : "")\(rest)"
    }
}
