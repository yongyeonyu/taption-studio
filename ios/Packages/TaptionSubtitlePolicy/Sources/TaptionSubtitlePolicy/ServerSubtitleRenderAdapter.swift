import CoreGraphics
import Foundation

public struct ServerSubtitlePreviewFrame: Equatable, Sendable {
    public let frameIndex: Int
    public let activeCueID: String?
    public let text: String
    public let plan: SubtitleRenderPlan
    public let contentFrame: CGRect
    public let backgroundFrame: CGRect?

    public init(
        frameIndex: Int,
        activeCueID: String?,
        text: String,
        plan: SubtitleRenderPlan,
        contentFrame: CGRect,
        backgroundFrame: CGRect?
    ) {
        self.frameIndex = frameIndex
        self.activeCueID = activeCueID
        self.text = text
        self.plan = plan
        self.contentFrame = contentFrame
        self.backgroundFrame = backgroundFrame
    }
}

public struct ServerSubtitleFrameRange: Equatable, Sendable {
    public let startFrame: Int
    public let endFrameExclusive: Int

    public init(startFrame: Int, endFrameExclusive: Int) {
        self.startFrame = max(0, startFrame)
        // Int.max has no representable successor, so this range is empty.
        self.endFrameExclusive = self.startFrame == Int.max
            ? Int.max : max(self.startFrame + 1, endFrameExclusive)
    }

    public func contains(_ frame: Int) -> Bool {
        frame >= startFrame && frame < endFrameExclusive
    }
}

/// Server-facing geometry and frame lookup. Text measurement/rasterization is
/// deliberately supplied by the host so CoreText, browser preview and output
/// adapters can use one immutable plan without importing Studio UI types.
public enum ServerSubtitleRenderAdapter {
    public static func frameRange(
        for cue: ServerSubtitleCueDTO,
        fps: Double
    ) -> ServerSubtitleFrameRange? {
        guard cue.startSeconds.isFinite, cue.endSeconds.isFinite else { return nil }
        let safeFPS = fps.isFinite && fps > 0 ? min(fps, 240) : 30
        let startTime = max(0, cue.startSeconds)
        let minimumEndTime = startTime + (1 / safeFPS)
        let endTime = max(startTime, cue.endSeconds, minimumEndTime)
        // Explicit frame coordinates are authoritative. Convert a timestamp
        // only for a missing coordinate, without trapping on oversized input.
        guard let start = cue.startFrame ?? Int(exactly: floor(startTime * safeFPS)),
              let end = cue.endFrameExclusive ?? Int(exactly: ceil(endTime * safeFPS)),
              start < Int.max else { return nil }
        return ServerSubtitleFrameRange(
            startFrame: start,
            endFrameExclusive: end
        )
    }

    public static func plan(
        style: ServerSubtitleStyleDTO,
        width: Int,
        height: Int,
        surface: SubtitleRenderSurface = .stylePreview
    ) -> SubtitleRenderPlan {
        SubtitleRenderPlan(
            style: style.renderStyle(),
            canvas: SubtitleRenderCanvas(width: width, height: height),
            surface: surface
        )
    }

    public static func previewFrame(
        cues: [ServerSubtitleCueDTO],
        frameIndex: Int,
        fps: Double,
        style: ServerSubtitleStyleDTO,
        width: Int,
        height: Int,
        measuredInkSize: CGSize,
        surface: SubtitleRenderSurface = .stylePreview
    ) -> ServerSubtitlePreviewFrame {
        let safeFPS = fps.isFinite && fps > 0 ? min(fps, 240) : 30
        let active = cues
            .filter { cue in
                guard let range = frameRange(for: cue, fps: safeFPS) else { return false }
                return range.contains(frameIndex)
                    && !cue.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            .last
        let normalizedStyle = style.normalized
        let renderPlan = plan(style: normalizedStyle, width: width, height: height, surface: surface)
        let fitWidth: CGFloat? = normalizedStyle.backgroundWidthMode == .fit
            ? max(24, min(CGFloat(width), CGFloat(width) * CGFloat(normalizedStyle.backgroundFitPercent) / 100))
            : nil
        let content = renderPlan.contentFrame(
            measuredInkSize: measuredInkSize,
            fitBackgroundWidth: fitWidth
        )
        return ServerSubtitlePreviewFrame(
            frameIndex: max(0, frameIndex),
            activeCueID: active?.id,
            text: active?.text ?? "",
            plan: renderPlan,
            contentFrame: content,
            backgroundFrame: renderPlan.backgroundFrame(for: content, fitWidth: fitWidth)
        )
    }
}
