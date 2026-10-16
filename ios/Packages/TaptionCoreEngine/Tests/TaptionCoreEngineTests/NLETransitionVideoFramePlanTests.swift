import Foundation
import Testing
@testable import TaptionCoreEngine

/// Frame-exact checks of the shared transition video plan. Expected values are
/// written from each effect's mathematical definition, not from the plan's
/// own helpers, so a curve change fails here.
@Suite("NLE transition video frame plan")
struct NLETransitionVideoFramePlanTests {
    private static let width = 1920.0
    private static let height = 1080.0

    private func parameters(_ pairs: [(String, String)]) -> [NLETransitionEffectParameter] {
        pairs.compactMap { NLETransitionEffectParameter(key: $0.0, value: $0.1) }
    }

    private func frame(
        _ kind: NLEClipTransition.Kind,
        _ offset: Int,
        of duration: Int,
        _ pairs: [(String, String)] = []
    ) throws -> NLETransitionVideoFramePlan {
        try #require(
            NLETransitionEffectDispatch.videoFrame(
                kind: kind,
                parameters: parameters(pairs),
                frameOffset: offset,
                durationFrames: duration
            )
        )
    }

    private func maskWeight(
        _ plan: NLETransitionVideoFramePlan,
        x: Double,
        y: Double
    ) throws -> Double {
        guard case .mask(let mask) = plan.composite else {
            Issue.record("expected mask composite, got \(plan.composite)")
            return .nan
        }
        return mask.rightWeight(x: x, y: y, width: Self.width, height: Self.height)
    }

    // MARK: Endpoints and A/B ordering for every effect

    @Test func everyEffectStartsAsExactAAndEndsAsExactB() throws {
        #expect(NLEClipTransition.Kind.allCases.count == 13)
        for kind in NLEClipTransition.Kind.allCases {
            for duration in [2, 3, 12, 241] {
                let first = try frame(kind, 0, of: duration)
                let last = try frame(kind, duration - 1, of: duration)
                #expect(first.progress == 0, "\(kind.rawValue)")
                #expect(last.progress == 1, "\(kind.rawValue)")
                #expect(first.composite == .source(showsRight: false), "\(kind.rawValue) first")
                #expect(last.composite == .source(showsRight: true), "\(kind.rawValue) last")
            }
        }
    }

    @Test func outOfRangeOffsetsClampToTheTransitionBoundaries() throws {
        for kind in NLEClipTransition.Kind.allCases {
            let before = try frame(kind, -5, of: 10)
            let after = try frame(kind, 99, of: 10)
            #expect(before.frameOffset == 0)
            #expect(before.composite == .source(showsRight: false))
            #expect(after.frameOffset == 9)
            #expect(after.composite == .source(showsRight: true))
        }
    }

    @Test func oneFrameTransitionRendersTheEffectMidpoint() throws {
        let dissolve = try frame(.dissolve, 0, of: 1)
        #expect(dissolve.progress == 0.5)
        #expect(dissolve.composite == .crossBlend(rightWeight: 0.5))
        let push = try frame(.push, 0, of: 1, [("easing", "linear")])
        #expect(push.composite == .layers(
            left: .init(offsetX: -0.5),
            right: .init(offsetX: 0.5),
            rightOnTop: true,
            topOpacity: 1
        ))
    }

    @Test func zeroLengthTransitionIsAPureLeftSourceNotADivision() throws {
        let plan = try frame(.dissolve, 0, of: 0)
        #expect(plan.progress == 0)
        #expect(plan.durationFrames == 0)
        #expect(plan.composite == .source(showsRight: false))
    }

    @Test func hardCutSwitchesExactlyAtTheEditPoint() {
        for offset in 0..<10 {
            let plan = NLETransitionEffectDispatch.hardCutFrame(
                frameOffset: offset,
                durationFrames: 10,
                framesBeforeEditPoint: 4
            )
            #expect(plan.composite == .source(showsRight: offset >= 4))
        }
    }

    @Test func invalidParametersFailClosedInsteadOfRenderingDefaults() {
        #expect(NLETransitionEffectDispatch.videoFrame(
            kind: .linearWipe,
            parameters: parameters([("direction", "diagonal")]),
            frameOffset: 2,
            durationFrames: 5
        ) == nil)
        #expect(NLETransitionEffectDispatch.videoFrame(
            kind: .push,
            parameters: parameters([("future", "1")]),
            frameOffset: 2,
            durationFrames: 5
        ) == nil)
        let future = NLEClipTransition.Kind(rawValue: "futurePageCurl")!
        #expect(NLETransitionEffectDispatch.videoFrame(
            kind: future,
            parameters: [],
            frameOffset: 2,
            durationFrames: 5
        ) == nil)
    }

    // MARK: Per-effect midpoint curves (duration 5 -> offsets 0, 1, 2, 3, 4)

    @Test func dissolveFollowsLinearAndSmoothstepCurves() throws {
        for offset in 0..<5 {
            let p = Double(offset) / 4
            let linear = try frame(.dissolve, offset, of: 5)
            let smooth = try frame(.dissolve, offset, of: 5, [("easing", "smooth")])
            if offset > 0, offset < 4 {
                #expect(linear.composite == .crossBlend(rightWeight: p))
                #expect(smooth.composite == .crossBlend(rightWeight: p * p * (3 - 2 * p)))
            }
        }
    }

    @Test func dipToColorReachesPureColorAtMidpoint() throws {
        let mid = try frame(.dipToColor, 2, of: 5, [("color", "1,1,1,1")])
        #expect(mid.composite == .dip(
            color: .init(red: 1, green: 1, blue: 1),
            leftWeight: 0,
            colorWeight: 1,
            rightWeight: 0
        ))
        let quarter = try frame(.dipToColor, 1, of: 5)
        #expect(quarter.composite == .dip(
            color: .black,
            leftWeight: 0.5,
            colorWeight: 0.5,
            rightWeight: 0
        ))
        let threeQuarter = try frame(.dipToColor, 3, of: 5)
        #expect(threeQuarter.composite == .dip(
            color: .black,
            leftWeight: 0,
            colorWeight: 0.5,
            rightWeight: 0.5
        ))
        let halfAlphaRed = try frame(.dipToColor, 2, of: 5, [("color", "1,0,0,0.5")])
        #expect(halfAlphaRed.composite == .dip(
            color: .init(red: 0.5, green: 0, blue: 0),
            leftWeight: 0,
            colorWeight: 1,
            rightWeight: 0
        ))
    }

    @Test func linearWipeEdgeIsAtTheProgressFractionForEveryDirection() throws {
        let w = Self.width
        let h = Self.height
        let cases: [(String, (Double, Double), (Double, Double))] = [
            ("leftToRight", (0.25 * w, 0.5 * h), (0.75 * w, 0.5 * h)),
            ("rightToLeft", (0.75 * w, 0.5 * h), (0.25 * w, 0.5 * h)),
            ("topToBottom", (0.5 * w, 0.25 * h), (0.5 * w, 0.75 * h)),
            ("bottomToTop", (0.5 * w, 0.75 * h), (0.5 * w, 0.25 * h))
        ]
        for (direction, revealed, hidden) in cases {
            let mid = try frame(.linearWipe, 2, of: 5, [("direction", direction)])
            #expect(try maskWeight(mid, x: revealed.0, y: revealed.1) == 1, "\(direction)")
            #expect(try maskWeight(mid, x: hidden.0, y: hidden.1) == 0, "\(direction)")
        }
    }

    @Test func reversedWipeMirrorsDirectionButKeepsAThenB() throws {
        let first = try frame(.linearWipe, 0, of: 5, [("reverse", "true")])
        #expect(first.composite == .source(showsRight: false))
        let mid = try frame(.linearWipe, 1, of: 5, [("reverse", "true")])
        // Quarter progress from the right edge: x = 0.9W is B, 0.1W is A.
        #expect(try maskWeight(mid, x: 0.9 * Self.width, y: 10) == 1)
        #expect(try maskWeight(mid, x: 0.1 * Self.width, y: 10) == 0)
    }

    @Test func softWipeRampIsCenteredOnTheEdge() throws {
        let mid = try frame(
            .linearWipe,
            2,
            of: 5,
            [("softness", "0.1")]
        )
        // edge = 0.5 * 1.2 - 0.1 = 0.5; ramp half width 0.1.
        #expect(abs(try maskWeight(mid, x: 0.5 * Self.width, y: 1) - 0.5) < 1e-12)
        #expect(abs(try maskWeight(mid, x: 0.45 * Self.width, y: 1) - 0.75) < 1e-12)
        #expect(try maskWeight(mid, x: 0.39 * Self.width, y: 1) == 1)
        #expect(try maskWeight(mid, x: 0.61 * Self.width, y: 1) == 0)
    }

    @Test func diagonalWipeSweepsCornerToCorner() throws {
        let mid = try frame(.diagonalWipe, 2, of: 5)
        // s = (x + y) / (W + H); edge 0.5.
        #expect(try maskWeight(mid, x: 10, y: 10) == 1)
        #expect(try maskWeight(mid, x: Self.width - 10, y: Self.height - 10) == 0)
        #expect(try maskWeight(mid, x: Self.width - 10, y: 10) == 0)
        let opposite = try frame(
            .diagonalWipe,
            2,
            of: 5,
            [("direction", "bottomRightToTopLeft")]
        )
        #expect(try maskWeight(opposite, x: 10, y: 10) == 0)
        #expect(try maskWeight(opposite, x: Self.width - 10, y: Self.height - 10) == 1)
    }

    @Test func splitWipeOpensFromTheCenterSeam() throws {
        let mid = try frame(.splitWipe, 2, of: 5)
        // Vertical seam: s = |x/W - 0.5| * 2 < 0.5 -> 0.25W..0.75W is B.
        #expect(try maskWeight(mid, x: 0.5 * Self.width, y: 1) == 1)
        #expect(try maskWeight(mid, x: 0.3 * Self.width, y: 1) == 1)
        #expect(try maskWeight(mid, x: 0.2 * Self.width, y: 1) == 0)
        #expect(try maskWeight(mid, x: 0.8 * Self.width, y: 1) == 0)
        let closing = try frame(.splitWipe, 2, of: 5, [("reverse", "true")])
        #expect(try maskWeight(closing, x: 0.5 * Self.width, y: 1) == 0)
        #expect(try maskWeight(closing, x: 0.1 * Self.width, y: 1) == 1)
        let horizontal = try frame(.splitWipe, 2, of: 5, [("orientation", "horizontal")])
        #expect(try maskWeight(horizontal, x: 1, y: 0.5 * Self.height) == 1)
        #expect(try maskWeight(horizontal, x: 1, y: 0.1 * Self.height) == 0)
    }

    @Test func circleIrisReachesFarthestCornerOnlyAtTheEnd() throws {
        let mid = try frame(.circleIris, 2, of: 5, [("softness", "0")])
        let corner = (x: 0.5, y: 0.5)
        #expect(try maskWeight(mid, x: Self.width / 2, y: Self.height / 2) == 1)
        // The farthest-corner radius makes a corner pixel still A at p = 0.5.
        #expect(try maskWeight(mid, x: corner.x, y: corner.y) == 0)
        let late = try frame(.circleIris, 3, of: 5, [("softness", "0")])
        #expect(try maskWeight(late, x: corner.x, y: corner.y) == 0)
        let radius = 0.5 * hypot(Self.width / 2, Self.height / 2)
        #expect(try maskWeight(mid, x: Self.width / 2 + radius - 1, y: Self.height / 2) == 1)
        #expect(try maskWeight(mid, x: Self.width / 2 + radius + 1, y: Self.height / 2) == 0)
        let closing = try frame(.circleIris, 2, of: 5, [("reverse", "true"), ("softness", "0")])
        #expect(try maskWeight(closing, x: Self.width / 2, y: Self.height / 2) == 0)
        #expect(try maskWeight(closing, x: corner.x, y: corner.y) == 1)
    }

    @Test func boxIrisGrowsWithTheFrameAspect() throws {
        let mid = try frame(.boxIris, 2, of: 5)
        // Half extents: 0.25W and 0.25H around the center.
        #expect(try maskWeight(mid, x: 0.74 * Self.width, y: 0.74 * Self.height) == 1)
        #expect(try maskWeight(mid, x: 0.76 * Self.width, y: 0.5 * Self.height) == 0)
        #expect(try maskWeight(mid, x: 0.5 * Self.width, y: 0.76 * Self.height) == 0)
        let corner = try frame(
            .boxIris,
            2,
            of: 5,
            [("centerX", "0"), ("centerY", "1")]
        )
        // Center at the top-left corner: extents W and H, edge 0.5.
        #expect(try maskWeight(corner, x: 0.49 * Self.width, y: 0.49 * Self.height) == 1)
        #expect(try maskWeight(corner, x: 0.51 * Self.width, y: 0.1 * Self.height) == 0)
    }

    @Test func lumaFadeRevealsBrightPixelsFirstAndEndsCovered() throws {
        let early = try frame(.lumaFade, 1, of: 5, [("softness", "0")])
        guard case .lumaKey(let key) = early.composite else {
            Issue.record("expected luma key")
            return
        }
        // threshold = 1 - 0.25 with a zero-width ramp.
        #expect(key.rightWeight(red: 1, green: 1, blue: 1) == 1)
        #expect(key.rightWeight(red: 0.5, green: 0.5, blue: 0.5) == 0)
        let darkFirst = try frame(.lumaFade, 1, of: 5, [("order", "darkToLight"), ("softness", "0")])
        guard case .lumaKey(let dark) = darkFirst.composite else {
            Issue.record("expected luma key")
            return
        }
        #expect(dark.rightWeight(red: 0, green: 0, blue: 0) == 1)
        #expect(dark.rightWeight(red: 0.5, green: 0.5, blue: 0.5) == 0)
        // Rec. 709 weights: pure green is brighter than pure red.
        let mid = try frame(.lumaFade, 2, of: 5, [("softness", "0")])
        guard case .lumaKey(let midKey) = mid.composite else {
            Issue.record("expected luma key")
            return
        }
        #expect(midKey.rightWeight(red: 0, green: 1, blue: 0) == 1)
        #expect(midKey.rightWeight(red: 1, green: 0, blue: 0) == 0)
    }

    @Test func pushSlideAndRevealMoveTheExpectedLayers() throws {
        let linear = [("easing", "linear")]
        let push = try frame(.push, 1, of: 5, linear)
        #expect(push.composite == .layers(
            left: .init(offsetX: -0.25),
            right: .init(offsetX: 0.75),
            rightOnTop: true,
            topOpacity: 1
        ))
        let slide = try frame(.slide, 1, of: 5, [("easing", "linear"), ("direction", "down")])
        #expect(slide.composite == .layers(
            left: .identity,
            right: .init(offsetY: -0.75),
            rightOnTop: true,
            topOpacity: 1
        ))
        let reveal = try frame(.reveal, 1, of: 5, [("easing", "linear"), ("direction", "up")])
        #expect(reveal.composite == .layers(
            left: .init(offsetY: -0.25),
            right: .identity,
            rightOnTop: false,
            topOpacity: 1
        ))
        let smooth = try frame(.push, 1, of: 5)
        let eased = 0.25 * 0.25 * (3 - 2 * 0.25)
        #expect(smooth.easedProgress == eased)
        #expect(smooth.composite == .layers(
            left: .init(offsetX: -eased),
            right: .init(offsetX: 1 - eased),
            rightOnTop: true,
            topOpacity: 1
        ))
    }

    @Test func crossZoomScalesAboutTheCenterWhileBlending() throws {
        func layers(_ plan: NLETransitionVideoFramePlan)
            -> (NLETransitionLayerPlacement, NLETransitionLayerPlacement, Bool, Double)? {
            guard case .layers(let l, let r, let top, let opacity) = plan.composite else {
                Issue.record("expected layers")
                return nil
            }
            return (l, r, top, opacity)
        }
        let mid = try #require(layers(
            try frame(.crossZoom, 2, of: 5, [("easing", "linear"), ("zoomAmount", "0.4")])
        ))
        #expect(abs(mid.0.scale - 1.2) < 1e-12)
        #expect(abs(mid.1.scale - 1.2) < 1e-12)
        #expect(mid.0.offsetX == 0 && mid.1.offsetY == 0)
        #expect(mid.2)
        #expect(mid.3 == 0.5)
        let incomingOnly = try #require(layers(try frame(
            .crossZoom,
            1,
            of: 5,
            [("easing", "linear"), ("zoomAmount", "0.4"), ("emphasis", "in")]
        )))
        #expect(incomingOnly.0 == .identity)
        #expect(abs(incomingOnly.1.scale - 1.3) < 1e-12)
        #expect(incomingOnly.3 == 0.25)
    }

    @Test func blurDissolveRadiusIsRelativeToTheShortSide() throws {
        let mid = try frame(.blurDissolve, 2, of: 5, [("blurStrength", "27")])
        #expect(mid.composite == .blurredCrossBlend(
            rightWeight: 0.5,
            blurRadiusFractionOfShortSide: 27.0 / 1080.0
        ))
        let quarter = try frame(.blurDissolve, 1, of: 5)
        guard case .blurredCrossBlend(let weight, let fraction) = quarter.composite else {
            Issue.record("expected blurred blend")
            return
        }
        #expect(weight == 0.25)
        #expect(abs(fraction - sin(.pi * 0.25) * 20 / 1080) < 1e-15)
    }

    // MARK: Audio stays on the linear frame clock

    @Test func equalPowerAudioUsesLinearProgressForEveryEffect() {
        for kind in NLEClipTransition.Kind.allCases {
            let descriptor = NLETransitionEffectDispatch.effectDescriptor(for: kind)
            #expect(descriptor?.supportsEqualPowerAudio == true)
        }
        let first = NLETransitionEffectDispatch.framePlan(
            effect: .dissolve,
            audioMode: .equalPower,
            frameOffset: 0,
            durationFrames: 5
        )
        let mid = NLETransitionEffectDispatch.framePlan(
            effect: .dissolve,
            audioMode: .equalPower,
            frameOffset: 2,
            durationFrames: 5
        )
        let last = NLETransitionEffectDispatch.framePlan(
            effect: .dissolve,
            audioMode: .equalPower,
            frameOffset: 4,
            durationFrames: 5
        )
        #expect(first.leftAudioGain == 1)
        #expect(first.rightAudioGain == 0)
        #expect(abs(mid.leftAudioGain - 0.5.squareRoot()) < 1e-12)
        #expect(abs(mid.rightAudioGain - 0.5.squareRoot()) < 1e-12)
        #expect(abs(last.leftAudioGain) < 1e-12)
        #expect(last.rightAudioGain == 1)
    }

    @Test func videoAndAudioShareTheDiscreteProgressClock() throws {
        for duration in [1, 2, 7, 30] {
            for offset in 0..<duration {
                let audio = NLETransitionEffectDispatch.framePlan(
                    effect: .dissolve,
                    audioMode: .equalPower,
                    frameOffset: offset,
                    durationFrames: duration
                )
                let video = try frame(.dipToColor, offset, of: duration)
                #expect(audio.progress == video.progress)
            }
        }
    }
}
