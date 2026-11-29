import CoreGraphics
import Testing
@testable import Taption

/// PLAYRT1129: transport faster/slower buttons and the trackpad rate slide.
@Suite struct PlaybackRatePolicyTests {
    @Test func bandsAndDefaults() {
        #expect(PlaybackRatePolicy.fasterSteps == [1.25, 1.5, 1.75, 2])
        #expect(PlaybackRatePolicy.slowerSteps == [0.25, 0.5, 0.75])
        #expect(PlaybackRatePolicy.rateAfterTapping(.faster, current: 1) == 1.5)
        #expect(PlaybackRatePolicy.rateAfterTapping(.slower, current: 1) == 0.5)
    }

    @Test func tappingTheActiveButtonAgainReturnsToNormal() {
        #expect(PlaybackRatePolicy.rateAfterTapping(.faster, current: 1.75) == 1)
        #expect(PlaybackRatePolicy.rateAfterTapping(.slower, current: 0.25) == 1)
    }

    @Test func tappingTheOtherButtonSwitchesBands() {
        #expect(PlaybackRatePolicy.rateAfterTapping(.slower, current: 2) == 0.5)
        #expect(PlaybackRatePolicy.rateAfterTapping(.faster, current: 0.75) == 1.5)
    }

    @Test func slidingMovesOneStepPerStepDistance() {
        let step = PlaybackRatePolicy.pointsPerStep
        #expect(PlaybackRatePolicy.rate(afterSliding: step, from: 1.5) == 1.75)
        #expect(PlaybackRatePolicy.rate(afterSliding: -step, from: 1.5) == 1.25)
        #expect(PlaybackRatePolicy.rate(afterSliding: step * 0.9, from: 1.5) == 1.5)
        #expect(PlaybackRatePolicy.rate(afterSliding: step, from: 0.5) == 0.75)
    }

    @Test func slidingStopsAtTheBandEnds() {
        let far = PlaybackRatePolicy.pointsPerStep * 20
        #expect(PlaybackRatePolicy.rate(afterSliding: far, from: 1.5) == 2)
        #expect(PlaybackRatePolicy.rate(afterSliding: -far, from: 1.5) == 1.25)
        #expect(PlaybackRatePolicy.rate(afterSliding: far, from: 0.5) == 0.75)
        #expect(PlaybackRatePolicy.rate(afterSliding: -far, from: 0.5) == 0.25)
    }

    @Test func slidingAtNormalRateStaysNormal() {
        #expect(PlaybackRatePolicy.rate(afterSliding: 200, from: 1) == 1)
    }
}

@Suite struct PlaybackRateButtonLayoutPolicyTests {
    @Test func stackClearsThePillOnEitherSide() {
        let margin = PlaybackShuttleGuideLayoutPolicy.nonOverlapMargin
        let height = PlaybackRateButtonLayoutPolicy.stackHeight(buttonSize: 44, spacing: 6)
        let above = PlaybackRateButtonLayoutPolicy.stackCenterY(
            playButtonMinY: 700, playButtonMaxY: 744, isAbove: true,
            buttonSize: 44, spacing: 6, buttonInset: 5, fastGuideVisible: false)
        #expect(above + height / 2 == 700 - 5 - margin)
        let below = PlaybackRateButtonLayoutPolicy.stackCenterY(
            playButtonMinY: 700, playButtonMaxY: 744, isAbove: false,
            buttonSize: 44, spacing: 6, buttonInset: 5, fastGuideVisible: false)
        #expect(below - height / 2 == 744 + 5 + margin)
    }

    @Test func stackMovesPastAVisibleFastSearchGuide() {
        let plain = PlaybackRateButtonLayoutPolicy.stackCenterY(
            playButtonMinY: 700, playButtonMaxY: 744, isAbove: false,
            buttonSize: 44, spacing: 6, buttonInset: 5, fastGuideVisible: false)
        let withGuide = PlaybackRateButtonLayoutPolicy.stackCenterY(
            playButtonMinY: 700, playButtonMaxY: 744, isAbove: false,
            buttonSize: 44, spacing: 6, buttonInset: 5, fastGuideVisible: true)
        #expect(withGuide - plain == PlaybackShuttleGuideLayoutPolicy.guideHeight
            + PlaybackShuttleGuideLayoutPolicy.nonOverlapMargin)
    }
}

@MainActor
@Suite struct PlaybackRateStoreTests {
    @Test func startsAtNormalRate() {
        #expect(PlaybackRateStore().rate == 1)
    }

    @Test func tapsAndSlideUpdateTheRate() {
        let store = PlaybackRateStore()
        store.tap(.faster)
        #expect(store.rate == 1.5)
        store.beginSlide()
        store.updateSlide(translation: PlaybackRatePolicy.pointsPerStep * 2)
        #expect(store.rate == 2)
        #expect(store.isSliding)
        store.endSlide(translation: PlaybackRatePolicy.pointsPerStep)
        #expect(store.rate == 1.75)
        #expect(!store.isSliding)
        store.tap(.faster)
        #expect(store.rate == 1)
    }
}
