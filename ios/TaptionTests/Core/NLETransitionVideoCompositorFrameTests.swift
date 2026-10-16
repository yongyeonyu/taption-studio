import CoreImage
import Foundation
import TaptionCoreEngine
import Testing
@testable import Taption

/// TRN015D: renders the production Core Image path for each effect and
/// compares pixels with the package frame plan's scalar definition. The
/// renderer and the scalar reference share no geometry code.
@Suite("NLE transition compositor frame truth")
struct NLETransitionVideoCompositorFrameTests {
    private static let width = 96
    private static let height = 54
    private static let bounds = CGRect(x: 0, y: 0, width: width, height: height)
    private static let context = CIContext(options: [
        .workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!,
        .cacheIntermediates: false
    ])

    private struct Pixel {
        let red: Double
        let green: Double
        let blue: Double
    }

    /// Linear RGBA float pixels, row 0 at the top of the picture.
    private struct Frame {
        let values: [Float]

        func pixel(x: Int, y: Int) -> Pixel {
            let index = (y * NLETransitionVideoCompositorFrameTests.width + x) * 4
            return Pixel(
                red: Double(values[index]),
                green: Double(values[index + 1]),
                blue: Double(values[index + 2])
            )
        }

        /// B weight for A = red and B = blue sources.
        func rightWeight(x: Int, y: Int) -> Double {
            pixel(x: x, y: y).blue
        }
    }

    private static func solid(_ red: Double, _ green: Double, _ blue: Double) -> CIImage {
        CIImage(color: CIColor(red: red, green: green, blue: blue)).cropped(to: bounds)
    }

    private static let red = solid(1, 0, 0)
    private static let blue = solid(0, 0, 1)

    private func render(_ image: CIImage) -> Frame {
        var values = [Float](repeating: 0, count: Self.width * Self.height * 4)
        values.withUnsafeMutableBytes { bytes in
            Self.context.render(
                image,
                toBitmap: bytes.baseAddress!,
                rowBytes: Self.width * 4 * MemoryLayout<Float>.size,
                bounds: Self.bounds,
                format: .RGBAf,
                colorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)
            )
        }
        return Frame(values: values)
    }

    private func effectPlan(
        _ kind: NLEClipTransition.Kind,
        _ pairs: [(String, String)]
    ) throws -> NLEMultisourceTransitionRenderPlan.EffectPlan {
        let transition = NLEClipTransition(
            leftClipID: "a",
            rightClipID: "b",
            kind: kind,
            durationFrames: 5
        )
        let details = NLEClipTransitionDetails(
            pair: transition.pair,
            kind: kind,
            framesBeforeEditPoint: 2,
            framesAfterEditPoint: 3,
            parameters: pairs.compactMap {
                NLETransitionEffectParameter(key: $0.0, value: $0.1)
            }
        )
        let descriptor = try #require(
            NLETransitionEffectDispatch.effectDescriptor(for: kind)
        )
        let parameters = try #require(
            NLETransitionEffectDispatch.resolvedParameters(
                for: transition,
                details: details
            )
        )
        return .init(pair: transition.pair, descriptor: descriptor, parameters: parameters)
    }

    private func renderedFrame(
        _ kind: NLEClipTransition.Kind?,
        offset: Int,
        duration: Int = 5,
        _ pairs: [(String, String)] = [],
        left: CIImage = red,
        right: CIImage = blue
    ) throws -> (Frame, NLETransitionVideoFramePlan) {
        let effect = try kind.map { try effectPlan($0, pairs) }
        let plan = NLETransitionVideoCompositor.framePlan(
            effect: effect,
            frameOffset: offset,
            durationFrames: duration,
            framesBeforeEditPoint: 2
        )
        let image = NLETransitionVideoCompositor.composedTransitionImage(
            left: left,
            right: right,
            composite: plan.composite,
            bounds: Self.bounds
        )
        return (render(image), plan)
    }

    private func isRed(_ pixel: Pixel) -> Bool {
        abs(pixel.red - 1) < 0.01 && pixel.green < 0.01 && pixel.blue < 0.01
    }

    private func isBlue(_ pixel: Pixel) -> Bool {
        pixel.red < 0.01 && pixel.green < 0.01 && abs(pixel.blue - 1) < 0.01
    }

    // MARK: Endpoints and edit point

    @Test func everyEffectRendersPureAOnTheFirstFrameAndPureBOnTheLast() throws {
        for kind in NLEClipTransition.Kind.allCases {
            let first = try renderedFrame(kind, offset: 0).0
            let last = try renderedFrame(kind, offset: 4).0
            for (x, y) in [(0, 0), (48, 27), (95, 53), (10, 40)] {
                #expect(isRed(first.pixel(x: x, y: y)), "\(kind.rawValue) first \(x),\(y)")
                #expect(isBlue(last.pixel(x: x, y: y)), "\(kind.rawValue) last \(x),\(y)")
            }
        }
    }

    @Test func nonExecutableEffectCutsExactlyAtTheEditPoint() throws {
        for offset in 0..<5 {
            let frame = try renderedFrame(nil, offset: offset).0
            let pixel = frame.pixel(x: 48, y: 27)
            #expect(offset < 2 ? isRed(pixel) : isBlue(pixel), "offset \(offset)")
        }
    }

    // MARK: Mask effects against the scalar field definition

    @Test func maskEffectsMatchThePackageFieldAwayFromTheEdge() throws {
        let cases: [(NLEClipTransition.Kind, [(String, String)])] = [
            (.linearWipe, [("direction", "leftToRight")]),
            (.linearWipe, [("direction", "topToBottom")]),
            (.linearWipe, [("direction", "bottomToTop"), ("reverse", "true")]),
            (.linearWipe, [("direction", "rightToLeft"), ("softness", "0.2")]),
            (.diagonalWipe, [("direction", "topRightToBottomLeft")]),
            (.diagonalWipe, [("direction", "bottomLeftToTopRight"), ("softness", "0.1")]),
            (.splitWipe, []),
            (.splitWipe, [("orientation", "horizontal"), ("reverse", "true")]),
            (.circleIris, [("softness", "0")]),
            (.circleIris, [("centerX", "0.2"), ("centerY", "0.8"), ("reverse", "true")]),
            (.boxIris, []),
            (.boxIris, [("centerX", "0.25"), ("centerY", "0.25"), ("reverse", "true")])
        ]
        for (kind, pairs) in cases {
            for offset in 1...3 {
                let (frame, plan) = try renderedFrame(kind, offset: offset, pairs)
                guard case .mask(let mask) = plan.composite else {
                    Issue.record("\(kind.rawValue) is not a mask")
                    continue
                }
                var compared = 0
                for y in stride(from: 1, to: Self.height, by: 4) {
                    for x in stride(from: 1, to: Self.width, by: 4) {
                        let px = Double(x) + 0.5
                        let py = Double(y) + 0.5
                        let expected = mask.rightWeight(
                            x: px,
                            y: py,
                            width: Double(Self.width),
                            height: Double(Self.height)
                        )
                        // Skip pixels within 1.5 px of a hard edge, where
                        // renderer anti-aliasing is allowed to differ.
                        let neighbors = [(-1.5, 0.0), (1.5, 0.0), (0.0, -1.5), (0.0, 1.5)]
                            .map {
                                mask.rightWeight(
                                    x: px + $0.0,
                                    y: py + $0.1,
                                    width: Double(Self.width),
                                    height: Double(Self.height)
                                )
                            }
                        let isNearHardEdge = mask.feather == 0
                            && neighbors.contains { $0 != expected }
                        guard !isNearHardEdge else { continue }
                        compared += 1
                        let actual = frame.rightWeight(x: x, y: y)
                        #expect(
                            abs(actual - expected) < 0.06,
                            "\(kind.rawValue) \(pairs) offset \(offset) at \(x),\(y): \(actual) vs \(expected)"
                        )
                    }
                }
                #expect(compared > 100, "\(kind.rawValue) compared \(compared)")
            }
        }
    }

    @Test func discriminatingWipeOrientationIsNotMirrored() throws {
        // Quarter progress top-to-bottom: the top rows are B, bottom rows A.
        let frame = try renderedFrame(.linearWipe, offset: 1, [("direction", "topToBottom")]).0
        #expect(isBlue(frame.pixel(x: 48, y: 3)))
        #expect(isRed(frame.pixel(x: 48, y: 50)))
        // A reversed wipe must still begin on A (the pre-TRN015D renderer
        // showed B on the first frame).
        let reversedFirst = try renderedFrame(.linearWipe, offset: 0, [("reverse", "true")]).0
        #expect(isRed(reversedFirst.pixel(x: 48, y: 27)))
    }

    // MARK: Blend and layer effects

    @Test func blendEffectsHitTheirDefinedMidpointValues() throws {
        let dissolve = try renderedFrame(.dissolve, offset: 2).0.pixel(x: 48, y: 27)
        #expect(abs(dissolve.red - 0.5) < 0.01 && abs(dissolve.blue - 0.5) < 0.01)
        let quarter = try renderedFrame(.dissolve, offset: 1).0.pixel(x: 48, y: 27)
        #expect(abs(quarter.red - 0.75) < 0.01 && abs(quarter.blue - 0.25) < 0.01)
        let dipBlack = try renderedFrame(.dipToColor, offset: 2).0.pixel(x: 48, y: 27)
        #expect(dipBlack.red < 0.01 && dipBlack.blue < 0.01)
        let dipWhite = try renderedFrame(.dipToColor, offset: 2, [("color", "1,1,1,1")])
            .0.pixel(x: 48, y: 27)
        #expect(abs(dipWhite.green - 1) < 0.01)
        let dipQuarter = try renderedFrame(.dipToColor, offset: 1).0.pixel(x: 48, y: 27)
        #expect(abs(dipQuarter.red - 0.5) < 0.01 && dipQuarter.blue < 0.01)
        let zoom = try renderedFrame(.crossZoom, offset: 2, [("easing", "linear")])
            .0.pixel(x: 48, y: 27)
        #expect(abs(zoom.red - 0.5) < 0.01 && abs(zoom.blue - 0.5) < 0.01)
        let blur = try renderedFrame(.blurDissolve, offset: 2).0.pixel(x: 48, y: 27)
        #expect(abs(blur.red - 0.5) < 0.02 && abs(blur.blue - 0.5) < 0.02)
    }

    @Test func pushSlideAndRevealPlaceLayersByTheirOffsets() throws {
        let push = try renderedFrame(.push, offset: 2, [("easing", "linear")]).0
        #expect(isRed(push.pixel(x: 20, y: 27)))
        #expect(isBlue(push.pixel(x: 76, y: 27)))
        let pushRight = try renderedFrame(
            .push, offset: 2, [("easing", "linear"), ("direction", "right")]
        ).0
        #expect(isBlue(pushRight.pixel(x: 20, y: 27)))
        #expect(isRed(pushRight.pixel(x: 76, y: 27)))
        let slideDown = try renderedFrame(
            .slide, offset: 2, [("easing", "linear"), ("direction", "down")]
        ).0
        #expect(isBlue(slideDown.pixel(x: 48, y: 5)))
        #expect(isRed(slideDown.pixel(x: 48, y: 48)))
        let revealUp = try renderedFrame(
            .reveal, offset: 2, [("easing", "linear"), ("direction", "up")]
        ).0
        #expect(isRed(revealUp.pixel(x: 48, y: 5)))
        #expect(isBlue(revealUp.pixel(x: 48, y: 48)))
    }

    @Test func lumaFadeRevealsBrightAPixelsFirst() throws {
        // A: white left half, black right half.
        let white = CIImage(color: .white).cropped(
            to: CGRect(x: 0, y: 0, width: Self.width / 2, height: Self.height)
        )
        let twoTone = white.composited(over: Self.solid(0, 0, 0))
        let (frame, _) = try renderedFrame(
            .lumaFade,
            offset: 2,
            [("softness", "0")],
            left: twoTone
        )
        #expect(isBlue(frame.pixel(x: 10, y: 27)))
        let dark = frame.pixel(x: 80, y: 27)
        #expect(dark.red < 0.01 && dark.blue < 0.01)
    }
}
