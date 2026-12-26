import CoreGraphics
import Foundation
import Testing
@testable import TaptionSubtitlePolicy

struct ServerSubtitleRenderAdapterTests {
    @Test func invalidTimesAndUnrepresentableFramesAreRejected() {
        for (start, end) in [(Double.nan, 1.0), (0.0, Double.infinity),
                             (Double.greatestFiniteMagnitude, Double.greatestFiniteMagnitude),
                             (0.0, Double(Int.max))] {
            let cue = ServerSubtitleCueDTO(id: "invalid", startSeconds: start, endSeconds: end, text: "x")
            #expect(ServerSubtitleRenderAdapter.frameRange(for: cue, fps: 30) == nil)
        }
        let maxStart = ServerSubtitleCueDTO(id: "max", startSeconds: 0, endSeconds: 1,
                                             text: "x", startFrame: Int.max, endFrameExclusive: Int.max)
        #expect(ServerSubtitleRenderAdapter.frameRange(for: maxStart, fps: 30) == nil)
        let empty = ServerSubtitleFrameRange(startFrame: Int.max, endFrameExclusive: Int.max)
        #expect(!empty.contains(Int.max))
    }

    @Test func canonicalFramesRemainAuthoritativeAndDurationIsAtLeastOneFrame() {
        let cue = ServerSubtitleCueDTO(id: "frames", startSeconds: 0, endSeconds: 1,
                                       text: "x", startFrame: 90, endFrameExclusive: 92)
        #expect(ServerSubtitleRenderAdapter.frameRange(for: cue, fps: 30)
                == ServerSubtitleFrameRange(startFrame: 90, endFrameExclusive: 92))
        let explicit = ServerSubtitleCueDTO(
            id: "canonical", startSeconds: .greatestFiniteMagnitude, endSeconds: .greatestFiniteMagnitude,
            text: "x", startFrame: 90, endFrameExclusive: 92
        )
        #expect(ServerSubtitleRenderAdapter.frameRange(for: explicit, fps: 30)
                == ServerSubtitleFrameRange(startFrame: 90, endFrameExclusive: 92))
        let short = ServerSubtitleCueDTO(id: "short", startSeconds: 0, endSeconds: 1,
                                         text: "x", startFrame: 90, endFrameExclusive: 90)
        #expect(ServerSubtitleRenderAdapter.frameRange(for: short, fps: 30)
                == ServerSubtitleFrameRange(startFrame: 90, endFrameExclusive: 91))
    }

    @Test func normalizesOnlyServerSafeStyleFields() {
        let style = ServerSubtitleStyleDTO(
            fontFamily: "  ",
            fontSize: 1000,
            lineSpacing: -1,
            verticalOffset: -1000,
            textColorHex: "abc",
            borderWidth: 99,
            backgroundOpacityPercent: 101
        ).normalized

        #expect(style.fontFamily == "Apple SD Gothic Neo")
        #expect(style.fontSize == 100)
        #expect(style.lineSpacing == 0)
        #expect(style.verticalOffset == -720)
        #expect(style.borderWidth == 20)
        #expect(style.backgroundOpacityPercent == 100)
        #expect(style.textColorHex == "#AABBCC")
    }

    @Test func previewUsesHalfOpenCueFramesAndSharedGeometry() {
        let result = ServerSubtitleRenderAdapter.previewFrame(
            cues: [
                ServerSubtitleCueDTO(id: "b", startSeconds: 0, endSeconds: 1, text: "first"),
                ServerSubtitleCueDTO(id: "a", startSeconds: 1, endSeconds: 2, text: "second")
            ],
            frameIndex: 30,
            fps: 30,
            style: ServerSubtitleStyleDTO(fontSize: 42),
            width: 1920,
            height: 1080,
            measuredInkSize: CGSize(width: 400, height: 80)
        )

        #expect(result.activeCueID == "a")
        #expect(result.text == "second")
        #expect(result.plan.fontSize == 21)
        #expect(result.contentFrame.width == 400)
    }

    @Test func previewPrefersCanonicalFrameRangeWhenProvided() {
        let cue = ServerSubtitleCueDTO(
            id: "canonical",
            startSeconds: 0.01,
            endSeconds: 0.02,
            text: "frame exact",
            startFrame: 10,
            endFrameExclusive: 20
        )
        let style = ServerSubtitleStyleDTO()
        let before = ServerSubtitleRenderAdapter.previewFrame(
            cues: [cue], frameIndex: 0, fps: 30, style: style,
            width: 1920, height: 1080, measuredInkSize: CGSize(width: 200, height: 60)
        )
        let inside = ServerSubtitleRenderAdapter.previewFrame(
            cues: [cue], frameIndex: 10, fps: 30, style: style,
            width: 1920, height: 1080, measuredInkSize: CGSize(width: 200, height: 60)
        )
        let after = ServerSubtitleRenderAdapter.previewFrame(
            cues: [cue], frameIndex: 20, fps: 30, style: style,
            width: 1920, height: 1080, measuredInkSize: CGSize(width: 200, height: 60)
        )
        #expect(before.activeCueID == nil)
        #expect(inside.activeCueID == "canonical")
        #expect(after.activeCueID == nil)
    }

    @Test func previewCarriesFitBackgroundWidthIntoSharedGeometry() {
        let result = ServerSubtitleRenderAdapter.previewFrame(
            cues: [ServerSubtitleCueDTO(id: "1", startSeconds: 0, endSeconds: 1, text: "fit")],
            frameIndex: 0,
            fps: 30,
            style: ServerSubtitleStyleDTO(
                alignment: .left,
                backgroundWidthMode: .fit,
                backgroundFitPercent: 70
            ),
            width: 1920,
            height: 1080,
            measuredInkSize: CGSize(width: 400, height: 80)
        )

        #expect(result.contentFrame.midX == 960)
        #expect(result.backgroundFrame?.width == 1354)
    }

    @Test func previewKeepsRendererMinimumDurationAfterFlooredStart() {
        let cue = ServerSubtitleCueDTO(id: "short", startSeconds: 1.03, endSeconds: 1.03, text: "one frame")
        let frame31 = ServerSubtitleRenderAdapter.previewFrame(
            cues: [cue],
            frameIndex: 31,
            fps: 30,
            style: ServerSubtitleStyleDTO(),
            width: 1920,
            height: 1080,
            measuredInkSize: CGSize(width: 100, height: 40)
        )

        #expect(frame31.activeCueID == "short")
    }

    @Test func coreTextRasterizerProducesTransparentOverlayPixels() {
        let image = ServerSubtitleCoreTextRasterizer.rasterize(
            text: "서버 미리보기",
            style: ServerSubtitleStyleDTO(),
            width: 320,
            height: 180
        )

        #expect(image?.width == 320)
        #expect(image?.height == 180)
        let data = image?.dataProvider?.data as Data?
        #expect(data?.contains { $0 > 0 } == true)
    }
}
