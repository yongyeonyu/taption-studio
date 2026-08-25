import CoreGraphics
import Testing
@testable import TaptionSubtitlePolicy

struct SubtitleRenderingTests {
    @Test func presentationGeometryOwnsReferenceScaleAndAspectFit() {
        #expect(SubtitlePresentationGeometry.referenceVideoWidth == 3840)
        #expect(SubtitlePresentationGeometry.referenceVideoHeight == 2160)
        #expect(SubtitlePresentationGeometry.widthScale(for: 1920) == 0.5)
        #expect(SubtitlePresentationGeometry.heightScale(for: 1080) == 0.5)

        let fitted = SubtitlePresentationGeometry.aspectFitRect(
            contentSize: CGSize(width: 1920, height: 1080),
            in: CGRect(x: 0, y: 0, width: 1000, height: 1000)
        )
        #expect(abs(fitted.width - 1000) < 0.0001)
        #expect(abs(fitted.height - 562.5) < 0.0001)
        #expect(abs(fitted.midY - 500) < 0.0001)
    }

    @Test func packagedOverlayLayoutOwnsStripFullCanvasAndSourceAspect() {
        let style = SubtitleRenderStyle(
            fontSize: 96,
            backgroundEnabled: true,
            backgroundMargin: 20,
            backgroundHeight: 40
        )
        let landscape = PackagedSubtitleOverlayLayoutPlan.make(
            style: style,
            renderWidth: 3840,
            sourceVideoWidth: 3840,
            sourceVideoHeight: 2160
        )
        let portrait = PackagedSubtitleOverlayLayoutPlan.make(
            style: style,
            renderWidth: 1080,
            sourceVideoWidth: 1080,
            sourceVideoHeight: 1920
        )
        let full = PackagedSubtitleOverlayLayoutPlan.fullCanvas(
            renderWidth: 1919,
            renderHeight: 1079
        )

        #expect(landscape.referenceVideoHeight == 2160)
        #expect(landscape.renderHeight < landscape.referenceVideoHeight)
        #expect(landscape.renderHeight.isMultiple(of: 2))
        #expect(portrait.referenceVideoHeight == 1920)
        #expect(full.renderWidth == 1920)
        #expect(full.renderHeight == 1080)
        #expect(full.referenceVideoHeight == 1080)
    }

    @Test func everySurfaceUsesOneWidthDrivenPlan() {
        let style = SubtitleRenderStyle(
            fontSize: 42,
            lineSpacing: 10,
            borderWidth: 4,
            shadowOffsetX: -5,
            shadowOffsetY: 5,
            backgroundEnabled: true,
            backgroundMargin: 12,
            backgroundHeight: 20,
            backgroundCornerRadius: 8,
            backgroundExtraWidth: 40,
            exportedSpeakerDecoration: true,
            avatarSize: 42
        )
        let canvas = SubtitleRenderCanvas(width: 2160, height: 3840)
        let plans = SubtitleRenderSurface.allCases.map {
            SubtitleRenderPlan(style: style, canvas: canvas, surface: $0)
        }

        #expect(Set(plans.map(\.fontSize)).count == 1)
        #expect(Set(plans.map(\.backgroundMargin)).count == 1)
        #expect(Set(plans.map(\.backgroundHeight)).count == 1)
        #expect(Set(plans.map(\.avatarSize)).count == 1)
        #expect(plans[0].fontSize == 24)
        #expect(plans[0].backgroundMargin == 7)
        #expect(plans[0].backgroundHeight == 11)
    }

    @Test func topRasterSafetyPreventsGlyphCrop() {
        let style = SubtitleRenderStyle(
            fontSize: 30,
            borderWidth: 8,
            shadowOffsetY: -12,
            backgroundEnabled: true,
            backgroundMargin: 16,
            backgroundHeight: 24,
            topRasterMargin: 32
        )
        let plan = SubtitleRenderPlan(
            style: style,
            canvas: SubtitleRenderCanvas(width: 3840, height: 2160),
            surface: .burnedVideo
        )

        #expect(plan.topRasterMargin == 32)
        #expect(plan.bottomRasterMargin == 26)
        #expect(plan.rasterHeight(for: 90, lineCount: 2) >= 90 + 32 + 26 + 24)
    }

    @Test func verticalPositionUsesTheShared720LineAuthoringCanvas() {
        let style = SubtitleRenderStyle(fontSize: 30, verticalOffset: 120)
        let fullHD = SubtitleRenderPlan(
            style: style,
            canvas: SubtitleRenderCanvas(width: 1920, height: 1080),
            surface: .player
        )
        let portrait4K = SubtitleRenderPlan(
            style: style,
            canvas: SubtitleRenderCanvas(width: 2160, height: 3840),
            surface: .burnedVideo
        )

        #expect(fullHD.verticalOffset == 180)
        #expect(portrait4K.verticalOffset == 640)
    }

    @Test func rasterContentFrameKeepsRaisedTextInsideTheExpandedStrip() {
        let plan = SubtitleRenderPlan(
            style: SubtitleRenderStyle(fontSize: 30, verticalOffset: 720, topRasterMargin: 32),
            canvas: SubtitleRenderCanvas(width: 3840, height: 2160),
            surface: .burnedVideo
        )
        let frame = plan.rasterContentFrame(
            measuredInkSize: CGSize(width: 800, height: 90),
            lineCount: 1
        )
        let stripHeight = CGFloat(plan.rasterHeight(for: 90))

        #expect(frame.minY >= 0)
        #expect(frame.maxY <= stripHeight)
    }

    @Test func topSafetyHasPhysicalPixelFloorOnNarrowAspect() {
        let plan = SubtitleRenderPlan(
            style: SubtitleRenderStyle(fontSize: 30, topRasterMargin: 32),
            canvas: SubtitleRenderCanvas(width: 1080, height: 1920),
            surface: .subtitleVideo
        )

        #expect(plan.topRasterMargin >= 16)
        #expect(plan.bottomRasterMargin >= 12)
    }

    @Test func backgroundFrameTracksContentAndManualWidth() throws {
        let plan = SubtitleRenderPlan(
            style: SubtitleRenderStyle(
                fontSize: 40,
                alignment: .left,
                backgroundEnabled: true,
                backgroundMargin: 12,
                backgroundHeight: 20,
                backgroundExtraWidth: 40
            ),
            canvas: SubtitleRenderCanvas(width: 3840, height: 2160),
            surface: .player
        )
        let content = CGRect(x: 100, y: 1800, width: 800, height: 100)
        let background = try #require(plan.backgroundFrame(for: content))

        #expect(background.width == 904)
        #expect(background.height == 144)
        #expect(background.minX == 48)
        #expect(background.minY == 1778)
    }

    @Test func fitBackgroundWidthOverridesManualExtraWidth() throws {
        let plan = SubtitleRenderPlan(
            style: SubtitleRenderStyle(
                fontSize: 40,
                backgroundEnabled: true,
                backgroundMargin: 8,
                backgroundHeight: 10,
                backgroundExtraWidth: 100
            ),
            canvas: SubtitleRenderCanvas(width: 1920, height: 1080),
            surface: .stylePreview
        )
        let content = CGRect(x: 200, y: 800, width: 300, height: 50)
        let background = try #require(plan.backgroundFrame(for: content, fitWidth: 300))

        #expect(background.width == 308)
        #expect(background.height == 64)
    }

    @Test func enabledBackgroundWithZeroAdjustmentsStillCoversContent() throws {
        let plan = SubtitleRenderPlan(
            style: SubtitleRenderStyle(
                fontSize: 40,
                backgroundEnabled: true
            ),
            canvas: SubtitleRenderCanvas(width: 3840, height: 2160),
            surface: .fullscreen
        )
        let content = CGRect(x: 200, y: 800, width: 300, height: 50)
        let background = try #require(plan.backgroundFrame(for: content))

        #expect(background == content)
    }

    @Test func alignmentIsRetainedInTheImmutablePlan() {
        for alignment in [SubtitleRenderAlignment.left, .center, .right] {
            let plan = SubtitleRenderPlan(
                style: SubtitleRenderStyle(fontSize: 24, alignment: alignment),
                canvas: SubtitleRenderCanvas(width: 3840, height: 2160),
                surface: .fullscreen
            )
            let frame = plan.contentFrame(measuredInkSize: CGSize(width: 400, height: 100))
            #expect(plan.alignment == alignment)
            switch alignment {
            case .left: #expect(frame.minX == 154)
            case .center: #expect(frame.minX == 1720)
            case .right: #expect(frame.minX == 3286)
            }
        }
    }

    @Test func malformedMeasurementsAreContainedAtThePackageBoundary() throws {
        let plan = SubtitleRenderPlan(
            style: SubtitleRenderStyle(fontSize: 30, backgroundEnabled: true),
            canvas: SubtitleRenderCanvas(width: 3840, height: 2160),
            surface: .burnedVideo
        )

        let frame = plan.contentFrame(
            measuredInkSize: CGSize(width: CGFloat.infinity, height: CGFloat.nan),
            hasAvatar: true
        )
        #expect(frame.width == 0)
        #expect(frame.height == 0)
        #expect(frame.origin.x.isFinite)
        #expect(frame.origin.y.isFinite)

        let invalidBackground = plan.backgroundFrame(
            for: CGRect(
                x: CGFloat.nan,
                y: 10,
                width: 100,
                height: 30
            )
        )
        #expect(invalidBackground == nil)

        let safeRasterHeight = plan.rasterHeight(
            for: CGFloat.infinity,
            lineCount: Int.min
        )
        #expect(safeRasterHeight > 0)
        #expect(safeRasterHeight.isMultiple(of: 2))
    }
}
