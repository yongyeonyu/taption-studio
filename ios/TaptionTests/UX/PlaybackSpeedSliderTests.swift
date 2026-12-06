import CoreGraphics
import Testing
@testable import Taption

/// SPDSLD1205: the speed slider's stops, direction and placement.
@Suite struct PlaybackSpeedSliderPolicyTests {
    private typealias Policy = PlaybackSpeedSliderPolicy

    @Test func stopsAreEvenlySpacedFromTheSlowestToTheFastest() {
        #expect(Policy.stopCount == 40)
        #expect(Policy.minimumRate == 0.1)
        #expect(Policy.maximumRate == 4)
        let rates = (0..<Policy.stopCount).map(Policy.rate(atIndex:))
        for (lower, upper) in zip(rates, rates.dropFirst()) {
            #expect(abs((upper - lower) - Policy.rateStep) < 0.0001)
        }
        #expect(rates.contains(Policy.normalRate))
        #expect(Policy.rate(atIndex: Policy.normalIndex) == 1)
    }

    @Test func rightIsFasterAndLeftIsSlower() {
        let width: CGFloat = 390
        var previous = Policy.rate(atX: 0, trackWidth: width)
        #expect(previous == Policy.minimumRate)
        for x in stride(from: CGFloat(10), through: width, by: 10) {
            let rate = Policy.rate(atX: x, trackWidth: width)
            #expect(rate >= previous, "x=\(x)")
            previous = rate
        }
        #expect(previous == Policy.maximumRate)
        #expect(Policy.rate(atX: width * 0.75, trackWidth: width) > 1)
        #expect(Policy.rate(atX: width * 0.1, trackWidth: width) < 1)
    }

    @Test func touchesOutsideTheTrackStopAtItsEnds() {
        #expect(Policy.rate(atX: -80, trackWidth: 300) == Policy.minimumRate)
        #expect(Policy.rate(atX: 900, trackWidth: 300) == Policy.maximumRate)
        #expect(Policy.rate(atX: 10, trackWidth: 0) == Policy.normalRate)
        #expect(Policy.rate(atX: .nan, trackWidth: 300) == Policy.normalRate)
    }

    @Test func everyStopRoundTripsThroughItsPosition() {
        let width: CGFloat = 624
        for index in 0..<Policy.stopCount {
            let rate = Policy.rate(atIndex: index)
            #expect(Policy.index(of: rate) == index)
            #expect(Policy.rate(atX: Policy.x(of: rate, trackWidth: width), trackWidth: width) == rate)
        }
    }

    @Test func ratesSnapIntoTheSupportedRange() {
        #expect(Policy.snapped(0) == 0.1)
        #expect(Policy.snapped(-3) == 0.1)
        #expect(Policy.snapped(9) == 4)
        #expect(Policy.snapped(1.26) == 1.3)
        #expect(Policy.snapped(.nan) == 1)
    }

    @Test func labelsAndMajorStops() {
        #expect(Policy.label(for: 1) == "x1.0")
        #expect(Policy.label(for: 0.1) == "x0.1")
        #expect(Policy.label(for: 2.5) == "x2.5")
        #expect(Policy.label(for: 4) == "x4.0")
        let majors = (0..<Policy.stopCount).filter(Policy.isMajorStop).map(Policy.rate(atIndex:))
        #expect(majors == [1, 2, 3, 4])
    }
}

@Suite struct PlaybackSpeedSliderLayoutPolicyTests {
    private typealias Layout = PlaybackSpeedSliderLayoutPolicy

    @Test func sliderStaysInsideTheEditor() {
        for available in [CGFloat(320), 744, 1024, 1366] {
            let width = Layout.width(availableWidth: available)
            #expect(width <= available - Layout.screenMargin * 2)
            for playX in [CGFloat(0), available / 2, available] {
                let center = Layout.centerX(
                    playButtonMidX: playX, sliderWidth: width, availableWidth: available
                )
                #expect(center - width / 2 >= Layout.screenMargin - 0.001)
                #expect(center + width / 2 <= available - Layout.screenMargin + 0.001)
            }
        }
    }

    @Test func wideEditorsGiveEveryStopFingerRoom() {
        let width = Layout.width(availableWidth: 1024)
        let perStop = Layout.trackWidth(sliderWidth: width)
            / CGFloat(PlaybackSpeedSliderPolicy.stopCount - 1)
        #expect(perStop == Layout.preferredPointsPerStop)
    }

    @Test func sliderClearsThePillAndTheFastSearchGuide() {
        let below = Layout.centerY(
            playButtonMinY: 100, playButtonMaxY: 144, isAbove: false,
            buttonInset: 6, fastGuideVisible: false
        )
        let above = Layout.centerY(
            playButtonMinY: 100, playButtonMaxY: 144, isAbove: true,
            buttonInset: 6, fastGuideVisible: false
        )
        #expect(below - Layout.height / 2 >= 144 + 6)
        #expect(above + Layout.height / 2 <= 100 - 6)
        let belowWithGuide = Layout.centerY(
            playButtonMinY: 100, playButtonMaxY: 144, isAbove: false,
            buttonInset: 6, fastGuideVisible: true
        )
        #expect(belowWithGuide - below >= PlaybackShuttleGuideLayoutPolicy.guideHeight)
    }
}

@MainActor
@Suite struct PlaybackRateStoreTests {
    @Test func holdTogglesTheSliderAndTheSpeedStaysWhenItHides() {
        let store = PlaybackRateStore()
        #expect(!store.isSliderPresented)
        #expect(store.rate == 1)
        store.toggleSlider()
        #expect(store.isSliderPresented)
        store.setRate(2.5)
        store.toggleSlider()
        #expect(!store.isSliderPresented)
        #expect(store.rate == 2.5)
    }

    @Test func storedSpeedIsAlwaysASupportedStop() {
        let store = PlaybackRateStore()
        store.setRate(7)
        #expect(store.rate == 4)
        store.setRate(0.02)
        #expect(store.rate == 0.1)
        store.setRate(1.44)
        #expect(store.rate == 1.4)
        store.resetToNormal()
        #expect(store.rate == 1)
    }
}
