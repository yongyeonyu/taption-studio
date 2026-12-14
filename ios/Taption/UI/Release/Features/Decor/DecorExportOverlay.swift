import CoreGraphics
import CoreImage
import FinalierDecorKit
import FinalierDecorRenderKit
import Foundation

/// TXTDCR1205: decoration for an export, drawn by the same `DecorRenderer`
/// the editor preview uses. One full-canvas image per frame that has
/// decoration; frames whose decoration does not move reuse one image.
nonisolated final class DecorExportOverlay: @unchecked Sendable {
    let document: DecorDocument
    let fps: Double
    let renderSize: CGSize
    private let environment: DecorRenderEnvironment
    private let firstFrame: Int
    private let endFrameExclusive: Int

    private let lock = NSLock()
    private var cache: [String: CIImage] = [:]
    private var recency: [String] = []
    private let capacity = 2

    /// nil when the document has nothing to draw, so an export without
    /// decoration runs exactly the code it ran before.
    init?(
        document: DecorDocument, fps: Double, renderSize: CGSize,
        images: DecorImageProvider = .shared
    ) {
        let visible = DecorDocument(items: document.items.filter { !$0.isHidden && $0.frameCount > 0 })
        guard !visible.items.isEmpty, fps > 0, renderSize.width >= 1, renderSize.height >= 1 else { return nil }
        self.document = visible
        self.fps = fps
        self.renderSize = renderSize
        firstFrame = visible.items.map(\.startFrame).min() ?? 0
        endFrameExclusive = visible.items.map(\.endFrameExclusive).max() ?? 0
        environment = DecorRenderEnvironment(
            canvasSize: renderSize,
            framesPerSecond: fps,
            calmsMotion: false,
            image: { source, elapsed in images.image(for: source, elapsedFrames: elapsed, framesPerSecond: fps) },
            fillImage: { sha256 in
                images.image(
                    for: .blob(sha256: sha256, byteSize: 0, typeIdentifier: "public.png"),
                    elapsedFrames: 0, framesPerSecond: fps)
            }
        )
    }

    /// The overlay for an export job's encoded decoration, or nil when there is
    /// none or it cannot be read (the export then burns subtitles only).
    static func make(data: Data?, fps: Double, renderSize: CGSize) -> DecorExportOverlay? {
        guard let data, let document = try? DecorDocumentCodec.decode(data) else { return nil }
        return DecorExportOverlay(document: document, fps: fps, renderSize: renderSize)
    }

    /// Names what this frame looks like. Two frames with the same key draw the
    /// same pixels; "" means no decoration is on screen.
    func appearanceKey(atFrame frame: Int) -> String {
        guard frame >= firstFrame, frame < endFrameExclusive else { return "" }
        return DecorTimeline.activeItems(in: document, atFrame: frame).map { item in
            Self.isStill(item, atFrame: frame, fps: fps) ? item.id : "\(item.id)@\(frame)"
        }.joined(separator: "|")
    }

    /// DECVID1214: the next frame at which this decoration may look different.
    /// The transparent subtitle video appends a frame only when what it shows
    /// changes, so it must stop at every item start and end, at the frame an
    /// exit animation begins, and on every frame while something moves.
    func nextChangeFrame(after frame: Int) -> Int {
        if !appearanceKey(atFrame: frame).isEmpty,
           DecorTimeline.activeItems(in: document, atFrame: frame)
            .contains(where: { !Self.isStill($0, atFrame: frame, fps: fps) }) {
            return frame + 1
        }
        var next = Int.max
        for item in document.items {
            var candidates = [item.startFrame, item.endFrameExclusive]
            let animation = item.animation.normalized()
            if animation.exit != .none {
                // `isStill` turns false once `end - frame <= exitFrames + 1`.
                candidates.append(item.endFrameExclusive - animation.exitFrames - 1)
            }
            for candidate in candidates where candidate > frame && candidate < next {
                next = candidate
            }
        }
        return next
    }

    /// The decoration of one frame as a bitmap sized to the render canvas, or
    /// nil when there is none. Same pixels and cache as `overlay(atFrame:)`.
    func cgImage(atFrame frame: Int) -> CGImage? {
        overlay(atFrame: frame)?.cgImage
    }

    /// True when the item is certain to look the same on the next frame.
    /// Anything that might move answers false, which only costs a redraw.
    static func isStill(_ item: DecorItem, atFrame frame: Int, fps: Double) -> Bool {
        let animation = item.animation.normalized()
        if animation.loop != .none { return false }
        if animation.entrance != .none, frame - item.startFrame <= animation.entranceFrames { return false }
        if animation.exit != .none, item.endFrameExclusive - frame <= animation.exitFrames + 1 { return false }
        switch item.content {
        case .text, .shape:
            return true
        case .image(let sticker):
            return !sticker.isAnimated
        case .drawing(let drawing):
            guard drawing.playback != .none else { return true }
            return frame - item.startFrame > DecorDrawingPlayback.replayFrames(drawing, framesPerSecond: fps)
                + animation.entranceFrames
        }
    }

    /// The decoration of one frame in Core Image coordinates (origin bottom
    /// left), sized to the render canvas, or nil when there is none.
    func overlay(atFrame frame: Int) -> CIImage? {
        let key = appearanceKey(atFrame: frame)
        guard !key.isEmpty else { return nil }
        lock.lock()
        if let cached = cache[key] {
            lock.unlock()
            return cached
        }
        lock.unlock()
        guard let image = DecorRenderer.makeImage(document, atFrame: frame, environment: environment) else {
            return nil
        }
        let output = CIImage(cgImage: image)
        lock.lock()
        defer { lock.unlock() }
        if cache[key] == nil {
            cache[key] = output
            recency.append(key)
            while recency.count > capacity { cache[recency.removeFirst()] = nil }
        }
        return output
    }
}
