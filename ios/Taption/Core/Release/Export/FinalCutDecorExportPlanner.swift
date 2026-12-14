import CoreGraphics
import FinalierDecorKit
import FinalierDecorRenderKit
import Foundation

/// FCPEMO1214: how a decoration item reaches Final Cut Pro.
///
/// Owner decisions 2026-12-13 (`EMOTICON_INTERCHANGE_DESIGN.md`): one editable
/// clip per sticker with the "Emoticons" role (1-1), keyframes where FCPXML can
/// express the motion and a short alpha movie per item otherwise (2-1).
nonisolated enum FinalCutDecorExportForm: String, Equatable, Sendable {
    /// One PNG, no motion.
    case still
    /// One PNG; entrance and exit become `adjust-transform`/`adjust-blend` keyframes.
    case keyframed
    /// One short HEVC-with-alpha movie: the motion has no keyframe form.
    case movie
}

/// One value of an animated parameter, at a frame of the item's own time
/// (0 = the item's first frame), on the export frame grid.
nonisolated struct FinalCutDecorKeyframe: Equatable, Sendable {
    let frame: Int
    let values: [Double]
}

/// Keyframe tracks of one item. A track is empty when that parameter does not move.
nonisolated struct FinalCutDecorKeyframes: Equatable, Sendable {
    /// `position` x y, percent of the frame height from the centre, y up.
    var position: [FinalCutDecorKeyframe] = []
    /// `scale` factor (the same for x and y).
    var scale: [FinalCutDecorKeyframe] = []
    /// `rotation` degrees, counter-clockwise.
    var rotation: [FinalCutDecorKeyframe] = []
    /// `adjust-blend amount`, 0...1.
    var opacity: [FinalCutDecorKeyframe] = []

    var isEmpty: Bool { position.isEmpty && scale.isEmpty && rotation.isEmpty && opacity.isEmpty }
}

/// One decoration item as one anchored clip of the FCPXML.
nonisolated struct FinalCutDecorExportItem: Equatable, Sendable {
    let itemID: String
    let name: String
    let form: FinalCutDecorExportForm
    /// 1-based among the emoticon lanes; the writer adds the highest subtitle lane.
    let lane: Int
    /// Export frames on the sequence (half-open).
    let startFrame: Int
    let endFrameExclusive: Int
    /// File name inside the bundle's `Media/` folder.
    let mediaFilename: String
    /// Pixel size of the PNG or movie. The item's centre is the media's centre.
    let mediaWidth: Int
    let mediaHeight: Int
    /// Rest values (FCPXML units, see `FinalCutDecorKeyframes`).
    let positionX: Double
    let positionY: Double
    let rotation: Double
    let opacity: Double
    let keyframes: FinalCutDecorKeyframes
    /// What the media shows: the item with its position, rotation and opacity
    /// removed (`centerX`/`centerY` = 0, drawn about the media centre). A still
    /// or keyframed item also has its animation removed.
    let renderItem: DecorItem
    /// Frame rate of `renderItem`'s frames.
    let decorFPS: Double

    var durationFrames: Int { endFrameExclusive - startFrame }
}

nonisolated enum FinalCutDecorExportPlanner {
    /// Entrances FCPXML can express: they only move, scale, turn and fade the whole item.
    static let keyframableEntrances: Set<DecorAnimation.Entrance> = [
        .none, .fade, .pop, .zoom, .bounce, .stamp, .spin,
        .slideFromLeft, .slideFromRight, .slideFromTop, .slideFromBottom
    ]

    /// Largest media side: the HEVC hardware encoder's limit, also used for PNGs
    /// so a sticker never becomes an unmanageable file.
    static let maximumMediaSide = 8_192

    /// - Parameters:
    ///   - document: the project's decoration.
    ///   - decorFPS: frame rate of the decoration's frames.
    ///   - exportFPS: frame rate of the FCPXML sequence.
    ///   - canvasWidth/canvasHeight: the sequence frame size in pixels.
    static func plan(
        document: DecorDocument,
        decorFPS: Double,
        exportFPS: Double,
        canvasWidth: Int,
        canvasHeight: Int
    ) -> [FinalCutDecorExportItem] {
        guard decorFPS > 0, exportFPS > 0, canvasWidth > 1, canvasHeight > 1 else { return [] }
        // Back to front, exactly as `DecorTimeline.activeItems` stacks them.
        let ordered = document.items.enumerated()
            .filter { !$0.element.isHidden && $0.element.frameCount > 0 && $0.element.opacity > 0.001 }
            .sorted { ($0.element.layer, $0.offset) < ($1.element.layer, $1.offset) }
            .map { $0.element.normalized() }
        let ranges = ordered.map { item in
            let start = exportFrame(item.startFrame, decorFPS: decorFPS, exportFPS: exportFPS)
            let end = max(start + 1, exportFrame(item.endFrameExclusive, decorFPS: decorFPS, exportFPS: exportFPS))
            return (start, end)
        }
        let lanes = lanes(for: ranges)
        let width = Double(canvasWidth)
        let height = Double(canvasHeight)
        let environment = DecorRenderEnvironment(
            canvasSize: CGSize(width: canvasWidth, height: canvasHeight), framesPerSecond: decorFPS)
        let referenceScale = Double(environment.referenceScale)

        return ordered.enumerated().map { index, item in
            let form = form(of: item, fps: decorFPS)
            let transform = item.transform
            let natural = DecorRenderer.naturalSize(of: item.content)
            let size = mediaSize(
                of: item, form: form, natural: natural, referenceScale: referenceScale, fps: decorFPS)
            let rest = position(centerX: transform.centerX, centerY: transform.centerY, width: width, height: height)
            let keyframes = form == .keyframed
                ? keyframes(
                    for: item, natural: natural, referenceScale: referenceScale,
                    canvasWidth: width, canvasHeight: height, decorFPS: decorFPS, exportFPS: exportFPS)
                : FinalCutDecorKeyframes()
            var renderItem = item
            renderItem.transform = DecorTransform(
                centerX: 0, centerY: 0, scale: transform.scale, rotationDegrees: 0,
                isFlippedHorizontally: transform.isFlippedHorizontally)
            renderItem.opacity = 1
            if form != .movie { renderItem.animation = .none }
            return FinalCutDecorExportItem(
                itemID: item.id,
                name: displayName(of: item, index: index),
                form: form,
                lane: lanes[index],
                startFrame: ranges[index].0,
                endFrameExclusive: ranges[index].1,
                mediaFilename: mediaFilename(index: index, form: form),
                mediaWidth: size.width,
                mediaHeight: size.height,
                positionX: rest.x,
                positionY: rest.y,
                rotation: -transform.rotationDegrees,
                opacity: item.opacity,
                keyframes: keyframes,
                renderItem: renderItem,
                decorFPS: decorFPS
            )
        }
    }

    // MARK: - Rules

    /// Still when nothing moves, keyframed when only the whole item moves,
    /// scales, turns or fades in and out, a movie otherwise.
    static func form(of rawItem: DecorItem, fps: Double) -> FinalCutDecorExportForm {
        let item = rawItem.normalized()
        let animation = item.animation.normalized()
        switch item.content {
        case .image(let sticker) where sticker.isAnimated:
            return .movie
        case .drawing(let drawing) where drawing.playback != .none:
            return .movie
        default:
            break
        }
        if animation.loop != .none { return .movie }
        if animation.entrance == .none && animation.exit == .none { return .still }
        guard keyframableEntrances.contains(animation.entrance),
              keyframableEntrances.contains(animation.exit) else { return .movie }
        // Text that moves word by word or letter by letter has no single transform.
        if case .text = item.content, animation.unit != .whole { return .movie }
        return .keyframed
    }

    /// Lanes 1, 2, 3… so that an item is above every earlier (further back) item
    /// it overlaps in time, and two items that overlap never share a lane.
    static func lanes(for ranges: [(Int, Int)]) -> [Int] {
        var lanes: [Int] = []
        for (index, range) in ranges.enumerated() {
            var lane = 1
            for earlier in 0..<index where ranges[earlier].0 < range.1 && range.0 < ranges[earlier].1 {
                lane = max(lane, lanes[earlier] + 1)
            }
            lanes.append(lane)
        }
        return lanes
    }

    /// `adjust-transform position` of a centre given in canvas fractions from the
    /// top left: percent of the frame height from the frame centre, y up.
    static func position(centerX: Double, centerY: Double, width: Double, height: Double) -> (x: Double, y: Double) {
        ((centerX - 0.5) * width / height * 100, (0.5 - centerY) * 100)
    }

    static func exportFrame(_ frame: Int, decorFPS: Double, exportFPS: Double) -> Int {
        if abs(decorFPS - exportFPS) < 0.000_1 { return frame }
        return Int((Double(frame) * exportFPS / decorFPS).rounded())
    }

    // MARK: - Keyframes

    /// Samples the app's own animation at every frame of the entrance and the
    /// exit, so Final Cut shows the same motion the burned export shows.
    static func keyframes(
        for item: DecorItem, natural: CGSize, referenceScale: Double, canvasWidth: Double, canvasHeight: Double,
        decorFPS: Double, exportFPS: Double
    ) -> FinalCutDecorKeyframes {
        let animation = item.animation.normalized()
        let length = item.frameCount
        // The evaluator gives each of in and out at most half of a short item.
        let entranceFrames = animation.entrance == .none ? 0 : min(animation.entranceFrames, max(1, length / 2))
        let exitFrames = animation.exit == .none ? 0 : min(animation.exitFrames, max(1, length / 2))
        var locals = Set<Int>()
        if entranceFrames > 0 { locals.formUnion(0...min(entranceFrames, length - 1)) }
        if exitFrames > 0 { locals.formUnion(max(0, length - 1 - exitFrames)...(length - 1)) }
        let samples = locals.sorted()
        guard !samples.isEmpty else { return FinalCutDecorKeyframes() }

        let transform = item.transform
        let flip = transform.isFlippedHorizontally ? -1.0 : 1.0
        let theta = transform.rotationDegrees * .pi / 180
        let restPosition = position(
            centerX: transform.centerX, centerY: transform.centerY, width: canvasWidth, height: canvasHeight)
        let unitWidth = Double(natural.width) * transform.scale * referenceScale

        var tracks = FinalCutDecorKeyframes()
        var positions: [FinalCutDecorKeyframe] = []
        var scales: [FinalCutDecorKeyframe] = []
        var rotations: [FinalCutDecorKeyframe] = []
        var opacities: [FinalCutDecorKeyframe] = []
        for local in samples {
            let state = DecorAnimationEvaluator.state(
                animation: animation, itemID: item.id, startFrame: item.startFrame,
                endFrameExclusive: item.endFrameExclusive, frame: item.startFrame + local)
            // Offsets are in the item's own (scaled, flipped, turned) space, y down.
            let ox = state.offsetX * unitWidth * flip
            let oy = state.offsetY * unitWidth
            let dx = ox * cos(theta) - oy * sin(theta)
            let dy = ox * sin(theta) + oy * cos(theta)
            let frame = exportFrame(local, decorFPS: decorFPS, exportFPS: exportFPS)
            positions.append(.init(
                frame: frame,
                values: [restPosition.x + dx / canvasHeight * 100, restPosition.y - dy / canvasHeight * 100]))
            scales.append(.init(frame: frame, values: [state.scale]))
            rotations.append(.init(
                frame: frame, values: [-(transform.rotationDegrees + flip * state.rotationDegrees)]))
            opacities.append(.init(frame: frame, values: [item.opacity * state.opacity]))
        }
        tracks.position = varies(positions) ? positions : []
        tracks.scale = varies(scales) ? scales : []
        tracks.rotation = varies(rotations) ? rotations : []
        tracks.opacity = varies(opacities) ? opacities : []
        return tracks
    }

    private static func varies(_ keyframes: [FinalCutDecorKeyframe]) -> Bool {
        guard let first = keyframes.first else { return false }
        return keyframes.contains { frame in
            zip(frame.values, first.values).contains { abs($0 - $1) > 0.000_01 }
        }
    }

    // MARK: - Media size

    /// Room around the natural box for outlines, shadows and glow.
    static func effectPadding(natural: CGSize) -> Double {
        Double(max(natural.width, natural.height)) * 0.2 + 80
    }

    /// Pixel size of the media; even sides (the HEVC encoder needs them), the
    /// item centred.
    static func mediaSize(
        of item: DecorItem, form: FinalCutDecorExportForm, natural: CGSize, referenceScale: Double, fps: Double
    ) -> (width: Int, height: Int) {
        let pad = effectPadding(natural: natural)
        var halfWidth = Double(natural.width) / 2
        var halfHeight = Double(natural.height) / 2
        if form == .movie {
            let reach = motionReach(of: item, natural: natural)
            halfWidth = reach.halfWidth
            halfHeight = reach.halfHeight
        }
        let pixels = item.transform.scale * referenceScale
        func side(_ half: Double) -> Int {
            let raw = Int(((half + pad) * 2 * pixels).rounded(.up))
            let even = raw + raw % 2
            return min(maximumMediaSide, max(2, even))
        }
        return (side(halfWidth), side(halfHeight))
    }

    /// Half extents, in unscaled reference pixels, that every frame of the
    /// item's motion stays inside.
    static func motionReach(of item: DecorItem, natural: CGSize) -> (halfWidth: Double, halfHeight: Double) {
        let animation = item.animation.normalized()
        let length = item.frameCount
        let stride = max(1, length / 2_400)
        var maxScale = 1.0
        var maxOffsetX = 0.0
        var maxOffsetY = 0.0
        var turns = false
        var local = 0
        while local < length {
            let state = DecorAnimationEvaluator.state(
                animation: animation, itemID: item.id, startFrame: item.startFrame,
                endFrameExclusive: item.endFrameExclusive, frame: item.startFrame + local)
            maxScale = max(maxScale, state.scale)
            maxOffsetX = max(maxOffsetX, abs(state.offsetX))
            maxOffsetY = max(maxOffsetY, abs(state.offsetY))
            if abs(state.rotationDegrees) > 0.01 { turns = true }
            local += stride
        }
        let width = Double(natural.width)
        let height = Double(natural.height)
        let diagonal = (width * width + height * height).squareRoot()
        let halfWidth = (turns ? diagonal : width) / 2 * maxScale + maxOffsetX * width
        let halfHeight = (turns ? diagonal : height) / 2 * maxScale + maxOffsetY * width
        return (halfWidth, halfHeight)
    }

    // MARK: - Names

    static func displayName(of item: DecorItem, index: Int) -> String {
        if case .text(let sticker) = item.content {
            let line = sticker.text
                .split(whereSeparator: \.isNewline).first.map(String.init)?
                .trimmingCharacters(in: .whitespaces) ?? ""
            if !line.isEmpty { return String(line.prefix(40)) }
        }
        return "Emoticon \(index + 1)"
    }

    /// `FINALiER-Emoticon-001.png`, `…-002.mov`: one file per item, in stacking order.
    static func mediaFilename(index: Int, form: FinalCutDecorExportForm) -> String {
        let number = String(index + 1)
        let padded = String(repeating: "0", count: max(0, 3 - number.count)) + number
        return "FINALiER-Emoticon-\(padded).\(form == .movie ? "mov" : "png")"
    }
}
