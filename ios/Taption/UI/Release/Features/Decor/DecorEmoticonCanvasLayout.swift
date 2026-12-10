import CoreGraphics
import FinalierDecorKit
import Foundation

/// EMOCNV1209 pure rules of the Emoticon Canvas row: which lane an item sits
/// in, where its bar is drawn, what a touch lands on and what a drag does.
///
/// The row is drawn directly under the global canvas and uses the same
/// frame-to-x mapping (`SubtitleGlobalCanvasFrameGeometry.unitPosition`), so a
/// bar lines up with the subtitle bars above it. Values in, values out.
nonisolated enum DecorEmoticonCanvasLayout {
    /// Lanes drawn before further overlaps share the last lane.
    static let maximumLanes = 4
    /// A bar never becomes too thin to see on a long video.
    static let minimumBarWidth: CGFloat = 3
    /// A touch reaches a thin bar as if it were this wide.
    static let minimumHitWidth: CGFloat = 44
    /// Width of the trim zone at each end of a bar.
    static let edgeZoneWidth: CGFloat = 14
    /// A bar narrower than this is moved as a whole; it has no trim zones.
    static let minimumWidthForEdgeZones: CGFloat = 44
    /// A touch that travels less than this is a tap.
    static let tapSlop: CGFloat = 6

    /// What an item is, for the bar's brightness and small picture.
    enum Kind: String, Equatable, Sendable, CaseIterable {
        case text, bubble, image, drawing, shape
    }

    struct Bar: Equatable, Identifiable, Sendable {
        let id: String
        let kind: Kind
        let lane: Int
        let rect: CGRect
        let startFrame: Int
        let endFrameExclusive: Int
        let isLocked: Bool
        let isHidden: Bool
        let isAttached: Bool

        /// Locked items and items that follow a subtitle stay where they are.
        var canChangeTime: Bool { !isLocked && !isAttached }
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

    /// First free lane for each item, earliest start first. Items that overlap
    /// in time never share a lane.
    static func lanes(for items: [DecorItem]) -> [String: Int] {
        let ordered = items.enumerated().sorted {
            ($0.element.startFrame, $0.element.layer, $0.offset) < ($1.element.startFrame, $1.element.layer, $1.offset)
        }
        var laneEnds: [Int] = []
        var result: [String: Int] = [:]
        for (_, item) in ordered {
            let end = max(item.startFrame + 1, item.endFrameExclusive)
            if let free = laneEnds.firstIndex(where: { $0 <= item.startFrame }) {
                laneEnds[free] = end
                result[item.id] = free
            } else {
                laneEnds.append(end)
                result[item.id] = laneEnds.count - 1
            }
        }
        return result
    }

    static func x(forFrame frame: Int, width: CGFloat, totalFrames: Int) -> CGFloat {
        width * CGFloat(SubtitleGlobalCanvasFrameGeometry.unitPosition(forFrame: frame, totalFrames: totalFrames))
    }

    /// The bars of a document in a row of `size`, in document order.
    static func bars(for document: DecorDocument, size: CGSize, totalFrames: Int) -> [Bar] {
        guard size.width > 0, size.height > 0, totalFrames > 0 else { return [] }
        let lanes = lanes(for: document.items)
        let laneCount = min(maximumLanes, max(1, (lanes.values.max() ?? 0) + 1))
        let laneHeight = size.height / CGFloat(laneCount)
        // Time, lock and attachment come from the kit's timeline contract
        // (`DecorLayerBar`); only the picture kind is read from the content.
        return zip(document.items, DecorTimeline.bars(for: document)).map { item, layerBar in
            let lane = min(lanes[layerBar.id] ?? 0, laneCount - 1)
            let startX = x(forFrame: layerBar.startFrame, width: size.width, totalFrames: totalFrames)
            let endX = x(forFrame: layerBar.endFrameExclusive, width: size.width, totalFrames: totalFrames)
            let width = max(minimumBarWidth, endX - startX)
            let originX = min(startX, max(0, size.width - width))
            return Bar(
                id: layerBar.id,
                kind: kind(of: item.content),
                lane: lane,
                rect: CGRect(
                    x: originX, y: CGFloat(lane) * laneHeight + 1,
                    width: width, height: max(1, laneHeight - 2)),
                startFrame: layerBar.startFrame,
                endFrameExclusive: layerBar.endFrameExclusive,
                isLocked: layerBar.isLocked,
                isHidden: layerBar.isHidden,
                isAttached: layerBar.isAttached
            )
        }
    }

    /// The bar a touch lands on. A bar under the finger wins; otherwise the
    /// nearest bar whose widened reach covers the touch.
    static func hit(at point: CGPoint, bars: [Bar]) -> Hit? {
        var best: (bar: Bar, distance: CGFloat)?
        for bar in bars {
            let reach = max(0, (minimumHitWidth - bar.rect.width) / 2)
            guard point.x >= bar.rect.minX - reach, point.x <= bar.rect.maxX + reach else { continue }
            let dx = max(0, max(bar.rect.minX - point.x, point.x - bar.rect.maxX))
            let dy = max(0, max(bar.rect.minY - point.y, point.y - bar.rect.maxY))
            let distance = dx + dy
            // Later items win a tie: they are drawn on top.
            if distance <= (best?.distance ?? .infinity) { best = (bar, distance) }
        }
        guard let bar = best?.bar else { return nil }
        return Hit(id: bar.id, zone: zone(atX: point.x, in: bar))
    }

    static func zone(atX x: CGFloat, in bar: Bar) -> Zone {
        guard bar.canChangeTime, bar.rect.width >= minimumWidthForEdgeZones else { return .body }
        if x <= bar.rect.minX + edgeZoneWidth { return .start }
        if x >= bar.rect.maxX - edgeZoneWidth { return .end }
        return .body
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
