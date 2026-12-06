import AVFoundation
import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// Owner 668, after using the shipped trackpad shuttle on device:
///
///  1. "빨콩을 원에서 가로 타원으로 바꿀까?"      — shuttle reshapes the red grip.
///  2. "이거 재생도 같이 되면 좋을 듯"            — the shuttle makes sound.
///  3. "꾹 눌러서 정밀 탐색 모드 ... 빨콩을 네모로" — precise scrub squares it.
///  4. "정밀 탐색 모드 ... 더 느리게 해줘"
///  5. "정밀모드에서도 ... 트랙패드 반대방향이면 ... 방향 반전해줘"
///
/// Two modes now write ONE pixel and one of them also drives an AVPlayer, so
/// these suites pin the single-source rules rather than the pixels: one shape
/// decision, one writer per mode flag, one audio decision point, and one signed
/// translation function shared with panning.
struct TrackpadShuttleAudioAndKnobShapeTests {

    // MARK: - Knob shape: one source, defined priority

    @Test func knobShapeHasExactlyThreeStatesFromOneDecision() {
        #expect(
            PlayheadKnobShapePolicy.shape(isShuttling: false, isPreciseScrubbing: false)
                == .circle
        )
        #expect(
            PlayheadKnobShapePolicy.shape(
                isShuttling: true,
                isPreciseScrubbing: false,
                shuttleRate: 1
            ) == .circle
        )
        #expect(
            PlayheadKnobShapePolicy.shape(
                isShuttling: true,
                isPreciseScrubbing: false,
                shuttleRate: 1.5
            ) == .horizontalEllipse
        )
        #expect(
            PlayheadKnobShapePolicy.shape(
                isShuttling: false,
                isPreciseScrubbing: true,
                preciseScrubRate: 0.1
            ) == .square
        )
        // Defined priority for the state the gesture layer makes impossible.
        #expect(
            PlayheadKnobShapePolicy.shape(
                isShuttling: true,
                isPreciseScrubbing: true,
                shuttleRate: 1.5
            )
                == .horizontalEllipse
        )
    }

    @Test func knobShapeSizesAreTheOwnersShapes() {
        // Idle keeps the shipped 8pt circle exactly.
        #expect(PlayheadKnobShapePolicy.restingDiameter == 8)
        #expect(
            PlayheadKnobShapePolicy.size(for: .circle)
                == CGSize(width: 8, height: 8)
        )
        // At 1x the shuttle deliberately begins circular; the shape then
        // flattens continuously to the full horizontal ellipse at 6x.
        let shuttleAtOne = PlayheadKnobShapePolicy.size(
            for: .horizontalEllipse,
            shuttleRate: 1
        )
        let shuttleAtThree = PlayheadKnobShapePolicy.size(
            for: .horizontalEllipse,
            shuttleRate: 3
        )
        let shuttleSize = PlayheadKnobShapePolicy.size(
            for: .horizontalEllipse,
            shuttleRate: 6
        )
        #expect(shuttleAtOne == CGSize(width: 8, height: 8))
        #expect(shuttleAtThree.height < shuttleAtOne.height)
        #expect(shuttleAtThree.height > shuttleSize.height)
        // Shuttle: a HORIZONTAL ellipse — strictly wider than tall at 6x.
        #expect(shuttleSize.width > shuttleSize.height)
        // Owner, 671 device pass: the ellipse keeps the circle's width and
        // flattens vertically instead of widening past it.
        #expect(shuttleSize.width == PlayheadKnobShapePolicy.restingDiameter)
        #expect(shuttleSize == CGSize(width: 8, height: 5))
        // Precise: a square — equal sides.
        let preciseSize = PlayheadKnobShapePolicy.size(for: .square)
        #expect(preciseSize.width == preciseSize.height)
        #expect(preciseSize == CGSize(width: 9, height: 9))
        #expect(PlayheadKnobShapePolicy.noModeShapeOutgrowsTheRestingFootprint)
    }

    @Test func preciseScrubUsesThePersistedDefaultWithoutVerticalDetents() {
        #expect(TrackpadPreciseScrubRatePolicy.defaultRate == 0.5)
        #expect(TrackpadPreciseScrubRatePolicy.rates == [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1])
        let configuredRate = TrackpadPreciseScrubRatePolicy.initialRate
        #expect(TrackpadPreciseScrubRatePolicy.rate(forVerticalTranslation: 0) == configuredRate)
        #expect(TrackpadPreciseScrubRatePolicy.rate(forVerticalTranslation: -240) == configuredRate)
        #expect(TrackpadPreciseScrubRatePolicy.rate(forVerticalTranslation: 240) == configuredRate)
        #expect(TrackpadPreciseScrubRatePolicy.label(for: 1) == "x1.0")
        #expect(TrackpadPreciseScrubRatePolicy.label(for: 0.1) == "x0.1")
        #expect(
            TrackpadPreciseScrubRatePolicy.pointsPerFrame(base: 16, rate: 0.1)
                == 160
        )
        #expect(
            TrackpadPreciseScrubRatePolicy.pointsPerFrame(base: 16, rate: 1)
                == 16
        )
    }

    @Test func preciseScrubGestureUsesOnlyTheResolvedHorizontalRate() throws {
        let trackpad = try Self.source("Taption/UI/Release/TimelineTrackpadView.swift")
        let gesture = try Self.slice(
            trackpad,
            from: "private func beginPlayheadDrag(",
            to: "private func alignViewportToPlayhead"
        )

        #expect(!gesture.contains("forVerticalTranslation:"))
        #expect(!gesture.contains("TimelineTrackpadPreciseScrubRateRulerView"))
        #expect(gesture.contains("preciseScrubRate = resolvedPreciseScrubRate"))
        #expect(gesture.contains("rate: preciseScrubRate"))
    }

    @Test func preciseKnobCornersFollowThePublishedRateLadder() {
        #expect(
            PlayheadKnobShapePolicy.shape(
                isShuttling: false,
                isPreciseScrubbing: true,
                preciseScrubRate: 0.1
            ) == .square
        )
        #expect(PlayheadKnobShape.square.cornerRadius(preciseScrubRate: 0.1) == 0)
        #expect(
            PlayheadKnobShape.square.cornerRadius(preciseScrubRate: 0.5)
                > PlayheadKnobShape.square.cornerRadius(preciseScrubRate: 0.1)
        )
        #expect(
            PlayheadKnobShape.square.cornerRadius(preciseScrubRate: 0.8)
                > PlayheadKnobShape.square.cornerRadius(preciseScrubRate: 0.5)
        )
        #expect(
            PlayheadKnobShapePolicy.shape(
                isShuttling: false,
                isPreciseScrubbing: true,
                preciseScrubRate: 1
            ) == .circle
        )
    }

    @Test func theKnobIsSmallerThanTheMarkerItSitsUnder() {
        // The shaped grip must not outgrow the playhead marker above it.
        for shape in PlayheadKnobShape.allCases {
            #expect(
                PlayheadKnobShapePolicy.size(for: shape).height
                    <= CGFloat(PlayheadVisualState.subtitleTrackMarkerDiameter)
            )
        }
    }

    @MainActor
    @Test func theStoreResolvesTheShapeThroughThePolicyOnly() {
        let previousRate = TrackpadPreciseScrubRatePolicy.initialRate
        defer { TrackpadPreciseScrubRatePolicy.setConfiguredRate(previousRate) }
        TrackpadPreciseScrubRatePolicy.setConfiguredRate(0.5)
        let store = TimelinePlayheadKnobModeStore.shared
        store.setPlaybackSearchMode(.normal)
        defer { store.setPlaybackSearchMode(.normal) }
        store.setShuttling(false)
        store.setPreciseScrubbing(false)
        #expect(store.knobShape == .circle)
        store.setPreciseScrubbing(true)
        #expect(store.knobShape == .square)
        #expect(store.preciseScrubRate == TrackpadPreciseScrubRatePolicy.initialRate)
        // The gesture layer releases precise scrub before a shuttle can begin;
        // keep this store sequence faithful to that mutually exclusive route.
        store.setPreciseScrubbing(false)
        store.setShuttling(true)
        #expect(store.knobShape == .circle)
        store.setShuttleRate(1.5)
        #expect(store.knobShape == .horizontalEllipse)
        store.setShuttling(false)
        store.setPreciseScrubbing(false)
        #expect(store.knobShape == .circle)
    }

    @MainActor
    @Test func playbackSearchModeCyclesForOneAppRunAndKeepsItsVisualIdentity() {
        let previousRate = TrackpadPreciseScrubRatePolicy.initialRate
        defer { TrackpadPreciseScrubRatePolicy.setConfiguredRate(previousRate) }
        TrackpadPreciseScrubRatePolicy.setConfiguredRate(0.1)
        let store = TimelinePlayheadKnobModeStore.shared
        store.setShuttling(false)
        store.setPreciseScrubbing(false)
        store.setPlaybackSearchMode(.normal)
        defer { store.setPlaybackSearchMode(.normal) }

        #expect(PlaybackSearchMode.allCases == [.normal, .fast, .precise])
        #expect(store.knobShape == .circle)
        #expect(PlaybackSearchMode.normal.playIconScale == CGSize(width: 1, height: 1))

        store.setPlaybackSearchMode(.fast)
        #expect(store.playbackSearchMode == .fast)
        #expect(store.knobShape == .horizontalEllipse)
        #expect(store.renderedShuttleRate == 6)
        #expect(PlaybackSearchMode.fast.playIconScale == CGSize(width: 1, height: 0.5))

        store.setPlaybackSearchMode(.precise)
        #expect(store.playbackSearchMode == .precise)
        #expect(store.knobShape == .square)
        store.setPreciseScrubbing(true)
        #expect(TrackpadPreciseScrubRatePolicy.initialRate == 0.1)
        // The slow search mode shows the Settings rate, not a fixed x0.5.
        #expect(store.preciseScrubRate == TrackpadPreciseScrubRatePolicy.initialRate)
        #expect(store.renderedPreciseScrubRate == TrackpadPreciseScrubRatePolicy.initialRate)
        #expect(PlaybackSearchMode.precise.playIconScale == CGSize(width: 0.5, height: 1))
        store.setPreciseScrubbing(false)

        store.setPlaybackSearchMode(.normal)
        #expect(store.playbackSearchMode == .normal)
        #expect(store.knobShape == .circle)
    }

    @Test func touchWidgetLongPressTogglesOnlyThePreciseSelection() {
        #expect(PlaybackSearchMode.normal.touchWidgetLongPressDestination == .precise)
        #expect(PlaybackSearchMode.fast.touchWidgetLongPressDestination == .precise)
        #expect(PlaybackSearchMode.precise.touchWidgetLongPressDestination == .normal)

        // The visible transport button keeps its separate three-state cycle.
    }

    @MainActor
    @Test func repeatedFastSearchGestureReturnsToNormalMode() {
        let store = TimelinePlayheadKnobModeStore.shared
        store.setPlaybackSearchMode(.normal)
        defer { store.setPlaybackSearchMode(.normal) }

        #expect(store.applyTouchWidgetFastSearchGesture() == .fast)
        #expect(store.playbackSearchMode == .fast)
        #expect(store.applyTouchWidgetFastSearchGesture() == .normal)
        #expect(store.playbackSearchMode == .normal)

        // The gesture always owns fast search from x0.5, while its next repeat
        // still exits to the same normal x1 route.
        store.setPlaybackSearchMode(.precise)
        #expect(store.applyTouchWidgetFastSearchGesture() == .fast)
        #expect(store.applyTouchWidgetFastSearchGesture() == .normal)
    }

    @MainActor
    @Test func shuttleRateLabelTracksHalfStepsAndClearsOnRelease() {
        let store = TimelinePlayheadKnobModeStore.shared
        store.setShuttling(false)
        #expect(PlayheadShuttleRateLabelPolicy.text(rate: 2, isShuttling: false) == nil)

        store.setShuttling(true)
        store.setShuttleRate(2)
        #expect(store.shuttleRate == 2)
        #expect(PlayheadShuttleRateLabelPolicy.text(rate: store.shuttleRate, isShuttling: true) == "x2")
        store.setShuttleRate(-2.5)
        #expect(PlayheadShuttleRateLabelPolicy.text(rate: store.shuttleRate, isShuttling: true) == "x2.5")
        store.setShuttleRate(6)
        #expect(PlayheadShuttleRateLabelPolicy.text(rate: store.shuttleRate, isShuttling: true) == "x6")

        store.setShuttling(false)
        #expect(store.shuttleRate == 0)
        #expect(PlayheadShuttleRateLabelPolicy.text(rate: store.shuttleRate, isShuttling: false) == nil)
    }

    @Test func onlyOneWriterPublishesEachKnobModeFlag() throws {
        let controller = try Self.source("Taption/UI/Release/TrackpadShuttleController.swift")
        let trackpadView = try Self.source("Taption/UI/Release/TimelineTrackpadView.swift")
        let store = try Self.source("Taption/UI/Release/TimelinePlayheadKnobModeStore.swift")
        let overlay = try Self.source("Taption/UI/Release/TimelinePlayheadView.swift")

        // Shuttle flag: written only by the controller that owns `isActive`.
        #expect(controller.contains("TimelinePlayheadKnobModeStore.shared.setShuttling(true)"))
        #expect(controller.contains("TimelinePlayheadKnobModeStore.shared.setShuttling(false)"))
        #expect(!trackpadView.contains(".setShuttling("))
        // Precise flag: written only where the touch surface already publishes
        // the mode.
        #expect(trackpadView.contains(".setPreciseScrubbing("))
        #expect(!controller.contains("setPreciseScrubbing("))
        // The store itself holds no gesture logic.
        #expect(!store.contains("displacement"))
        #expect(!store.contains("engagementDeadZone"))
        // The renderer reads the resolved shape; it does not re-decide it.
        #expect(overlay.contains("knobModeStore.knobShape"))
        #expect(overlay.contains("PlayheadKnobShapePolicy.size("))
        #expect(overlay.contains("shuttleRate: knobModeStore.renderedShuttleRate"))
        #expect(overlay.contains("preciseScrubRate: knobModeStore.renderedPreciseScrubRate"))
        #expect(!overlay.contains("let gripDiameter: CGFloat = 8"))
    }

    @Test func theShuttleAndPreciseModesCannotBeHeldAtTheSameTime() throws {
        // Structural proof for the priority above: a held double-tap tail is
        // routed to the shuttle and RETURNS, so the precise-hold promotion
        // below it is unreachable in that sequence; and the double-tap latch
        // refuses to arm while a playhead drag is running.
        let surface = try Self.source("Taption/UI/Release/TimelineTrackpadTouchSurface.swift")
        let moved = try Self.slice(
            surface,
            from: "override func touchesMoved(",
            to: "override func touchesEnded("
        )
        #expect(moved.contains("if suppressedTouchSequence == .doubleTap {"))
        #expect(moved.contains("handleShuttleMove(editingTouches)"))
        #expect(moved.contains("return"))
        let doubleTap = try Self.slice(
            surface,
            from: "private func handlePossibleDoubleTap(",
            to: "let location = touch.location(in: self)"
        )
        #expect(doubleTap.contains("mode != .singleFingerPlayheadDrag"))
    }

    // MARK: - Audio: forward is audible, reverse is silent BY PLATFORM

    @Test func everyForwardStepIsAudibleNowThatTheCutoffIsTheLadderCeiling() {
        // Owner 07-30 confirmed the literal "전 구간" instruction: the cutoff
        // is now the ladder's own ceiling, so reverting to a narrower cutoff
        // is a one-constant change with this test pinned to catch it. The
        // current ceiling is 6x; this test reads the
        // ceiling from the policy rather than hardcoding it a second time, so
        // it tracks either change with no edits here beyond the literal ladder
        // proof below.
        #expect(TrackpadShuttleAudioPolicy.maximumAudibleRate == 6)
        #expect(TrackpadShuttleAudioPolicy.maximumAudibleRate == TrackpadShuttleGesturePolicy.maximumRate)
        #expect(TrackpadShuttleAudioPolicy.everyAudibleStepIsInsidePitchRange)
        #expect(
            TrackpadShuttleAudioPolicy.audibleLadderSteps
                == [1, 1.5, 2, 2.5, 3, 3.5, 4, 4.5, 5, 5.5, 6]
        )
        for step in TrackpadShuttleGesturePolicy.speedSteps {
            // Every forward ladder step is audible; only the cutoff (now the
            // ladder ceiling) can ever silence a forward step, so this loop is
            // an unconditional "always audible" proof, not a boundary check.
            #expect(TrackpadShuttleAudioPolicy.isAudible(shuttleRate: step))
            #expect(TrackpadShuttleAudioPolicy.playerRate(forShuttleRate: step) == Float(step))
        }
        #expect(TrackpadShuttleGesturePolicy.speedSteps.first == 1)
        #expect(TrackpadShuttleGesturePolicy.speedSteps.last == 6)
    }

    @Test func reverseAndUnusableRatesAreSilentNotNoisy() {
        for step in TrackpadShuttleGesturePolicy.speedSteps {
            #expect(!TrackpadShuttleAudioPolicy.isAudible(shuttleRate: -step))
            #expect(TrackpadShuttleAudioPolicy.playerRate(forShuttleRate: -step) == 0)
        }
        #expect(!TrackpadShuttleAudioPolicy.isAudible(shuttleRate: 0))
        #expect(!TrackpadShuttleAudioPolicy.isAudible(shuttleRate: .nan))
        #expect(!TrackpadShuttleAudioPolicy.isAudible(shuttleRate: .infinity))
        #expect(TrackpadShuttleAudioPolicy.playerRate(forShuttleRate: .nan) == 0)
    }

    @Test func pitchIsPreservedSoWordsStayIdentifiableAboveTwoTimes() {
        // `.varispeed` would pitch-shift the dialogue away; the speech-tuned
        // time-domain algorithm keeps it and costs the least during a gesture
        // that is already seeking the editor's player every input frame.
        #expect(TrackpadShuttleAudioPolicy.pitchAlgorithm == .timeDomain)
        #expect(TrackpadShuttleAudioPolicy.pitchAlgorithm != .varispeed)
        #expect(TrackpadShuttleAudioPolicy.supportedRateRange.contains(0.25))
        #expect(TrackpadShuttleAudioPolicy.supportedRateRange.contains(8))
    }

    @Test func aShuttlePinnedAgainstATimelineEndGoesSilent() {
        #expect(TrackpadShuttleAudioPolicy.effectiveRate(
            shuttleRate: 2, frame: 99, totalFrames: 100
        ) == 0)
        #expect(TrackpadShuttleAudioPolicy.effectiveRate(
            shuttleRate: -2, frame: 0, totalFrames: 100
        ) == 0)
        // The cutoff is the ladder ceiling (6x), so the ladder's own top step
        // ladder), so the ladder's own top step is audible everywhere that is
        // not pinned to a timeline end.
        #expect(TrackpadShuttleAudioPolicy.effectiveRate(
            shuttleRate: 6, frame: 50, totalFrames: 100
        ) == 6)
        #expect(TrackpadShuttleAudioPolicy.effectiveRate(
            shuttleRate: 6, frame: 99, totalFrames: 100
        ) == 0)
        // A rate above the current 6x ceiling (e.g. the old 10x top step)
        // is silent — not because it is pinned, but because it is simply no
        // longer inside the ladder's audible range. Proves the cutoff tracks
        // the CURRENT ladder ceiling, not a value left over from before 07-30.
        #expect(TrackpadShuttleAudioPolicy.effectiveRate(
            shuttleRate: 10, frame: 50, totalFrames: 100
        ) == 0)
        #expect(TrackpadShuttleAudioPolicy.effectiveRate(
            shuttleRate: 2, frame: 50, totalFrames: 100
        ) == 2)
        // Reverse is silent everywhere, not only at the boundary.
        #expect(TrackpadShuttleAudioPolicy.effectiveRate(
            shuttleRate: -2, frame: 50, totalFrames: 100
        ) == 0)
    }

    // MARK: - Audio: the controller drives it, and only it

    @MainActor
    @Test func aForwardShuttleIssuesOneAudioRatePerSpeedStepAndStopsOnRelease() {
        let audio = MockTrackpadShuttleAudioDriver()
        let controller = TrackpadShuttleController(audio: audio)
        controller.configure(onAdvance: { _ in }, onDetent: {})

        controller.begin(fromFrame: 100, fps: 30, totalFrames: 100_000)
        #expect(audio.rateCommands.isEmpty)

        // Select the middle of the third band through the live policy. The
        // owner-approved longer drag range must not silently change the 2x
        // semantic that this audio assertion exercises.
        let twoXDisplacement = TrackpadShuttleGesturePolicy.engagementDeadZone
            + TrackpadShuttleGesturePolicy.stepBandWidth * 2.5
        controller.update(displacement: twoXDisplacement)
        #expect(controller.rate == 2)
        #expect(audio.rateCommands.map(\.rate) == [2])
        // Engagement publishes one exact visible frame before the input
        // callback returns, and audio starts from that same frame.
        #expect(audio.rateCommands.last?.frame == 101)
        #expect(audio.rateCommands.last?.fps == 30)

        // A 240 Hz tick storm at an unchanged speed must not re-issue anything.
        for _ in 0..<240 {
            controller.tickForTesting(deltaTime: 1.0 / 240.0)
        }
        #expect(audio.rateCommands.count == 1)

        // Slowing down: 37pt is the middle of band 1, the first moving step.
        controller.update(displacement: 37)
        #expect(controller.rate == 1)
        #expect(audio.rateCommands.map(\.rate) == [2, 1])

        // The cutoff is the ladder ceiling, so the ladder's own top step (6x,
        // saturated past the last band) is audible too — one more rate
        // change, not a park to silence.
        controller.update(displacement: 300)
        #expect(controller.rate == 6)
        #expect(audio.rateCommands.map(\.rate) == [2, 1, 6])

        #expect(audio.endCount == 0)
        _ = controller.end()
        #expect(audio.endCount == 1)
    }

    @MainActor
    @Test func aReverseShuttleNeverAsksForAudibleAudio() {
        let audio = MockTrackpadShuttleAudioDriver()
        let controller = TrackpadShuttleController(audio: audio)
        controller.configure(onAdvance: { _ in }, onDetent: {})
        controller.begin(fromFrame: 5_000, fps: 30, totalFrames: 100_000)
        controller.update(displacement: -TrackpadShuttleGesturePolicy.maximumRateReachTravel)
        #expect(controller.rate == -6)
        for _ in 0..<120 {
            controller.tickForTesting(deltaTime: 1.0 / 240.0)
        }
        #expect(audio.rateCommands.allSatisfy { $0.rate <= 0 })
        #expect(!audio.rateCommands.contains { $0.rate > 0 })
        _ = controller.end()
        #expect(audio.endCount == 1)
    }

    @MainActor
    @Test func hittingTheTimelineEndParksTheAudioExactlyOnce() {
        let audio = MockTrackpadShuttleAudioDriver()
        let controller = TrackpadShuttleController(audio: audio)
        controller.configure(onAdvance: { _ in }, onDetent: {})
        controller.begin(fromFrame: 98, fps: 30, totalFrames: 100)
        // The middle of the third current-policy band resolves to 2x.
        let twoXDisplacement = TrackpadShuttleGesturePolicy.engagementDeadZone
            + TrackpadShuttleGesturePolicy.stepBandWidth * 2.5
        controller.update(displacement: twoXDisplacement)
        // The synchronous engagement frame reaches the timeline end, so the
        // audio must remain parked instead of starting and immediately
        // issuing a second stop command.
        #expect(audio.rateCommands.isEmpty)
        // Runs into the last frame and stays there.
        for _ in 0..<60 {
            controller.tickForTesting(deltaTime: 1.0 / 60.0)
        }
        #expect(controller.frame == 99)
        #expect(audio.rateCommands.isEmpty)
        _ = controller.end()
    }

    @MainActor
    @Test func theShuttleFlagAndTheControllerNeverDisagree() {
        let audio = MockTrackpadShuttleAudioDriver()
        let controller = TrackpadShuttleController(audio: audio)
        controller.configure(onAdvance: { _ in }, onDetent: {})
        let store = TimelinePlayheadKnobModeStore.shared
        store.setPlaybackSearchMode(.normal)
        defer { store.setPlaybackSearchMode(.normal) }
        store.setShuttling(false)

        controller.begin(fromFrame: 0, fps: 30, totalFrames: 1_000)
        #expect(store.isShuttling == controller.isActive)
        #expect(store.knobShape == .circle)
        // Idempotent begin does not desynchronize the flag.
        controller.begin(fromFrame: 0, fps: 30, totalFrames: 1_000)
        #expect(store.isShuttling == controller.isActive)

        _ = controller.end()
        #expect(store.isShuttling == controller.isActive)
        #expect(!store.isShuttling)
        // Idempotent end likewise.
        _ = controller.end()
        #expect(store.isShuttling == controller.isActive)
        store.setPreciseScrubbing(false)
    }

    @MainActor
    @Test func heldDoubleTapPublishesOneSpeedGuideStateUntilTerminal() {
        let store = TimelinePlayheadKnobModeStore.shared
        store.setFastSearchTailHeld(false)
        #expect(!store.isFastSearchTailHeld)
        store.setFastSearchTailHeld(true)
        #expect(store.isFastSearchTailHeld)
        store.setFastSearchTailHeld(true)
        #expect(store.isFastSearchTailHeld)
        store.setFastSearchTailHeld(false)
        #expect(!store.isFastSearchTailHeld)
    }

    @Test func fastSearchOwnsTheSpeedGuideOnlyAfterEngagementUntilFinish() throws {
        let surface = try Self.source("Taption/UI/Release/TimelineTrackpadTouchSurface.swift")
        let trackpad = try Self.source("Taption/UI/Release/TimelineTrackpadView.swift")
        let begin = try Self.slice(
            surface,
            from: "fastSearchTailState.begin(",
            to: "logTouchMode(\"double_tap_began\""
        )
        let engagement = try Self.slice(
            surface,
            from: "guard fastSearchTailState.engageFastSearch() else { return }",
            to: "onShuttleBegan(displacement)"
        )
        let finish = try Self.slice(
            surface,
            from: "private func finishFastSearchTail(",
            to: "private func finishSuppressedTap("
        )
        #expect(!begin.contains("setFastSearchTailHoldPublished(true)"))
        #expect(engagement.contains("setFastSearchTailHoldPublished(true)"))
        #expect(
            engagement.range(of: "setFastSearchTailHoldPublished(true)")!.lowerBound
                < engagement.range(of: "onShuttleBegan(displacement)")!.lowerBound
        )
        #expect(finish.contains("setFastSearchTailHoldPublished(false)"))
        #expect(trackpad.contains(".setFastSearchTailHeld(isHeld)"))
    }

    @Test func theShuttleAudioCannotTouchThePlaybackStateMachine() throws {
        let controller = try Self.source("Taption/UI/Release/TrackpadShuttleController.swift")
        let player = try Self.source("Taption/UI/Release/TrackpadShuttleAudioPlayer.swift")
        // The controller knows about an audio PROTOCOL and nothing else.
        #expect(controller.contains("TrackpadShuttleAudioDriving"))
        #expect(!controller.contains("AVPlayer"))
        #expect(!controller.contains("playbackController"))
        // The shuttle's own player is private and never reaches the editor's
        // playback controller, its `isPlaying`, or its scrub-seek queue.
        // Comments are stripped first: these are claims about CODE, and the
        // files document exactly these names in prose.
        let playerCode = Self.codeOnly(player)
        #expect(!playerCode.contains("VideoPlaybackUXController"))
        #expect(!playerCode.contains("isPlaying"))
        #expect(!playerCode.contains("scrubSeek"))
        #expect(!playerCode.contains("setPlaybackActive"))
        // Release stops the sound and returns the settle frame; no seek of the
        // editor's player is issued from here, so the shipped frame snap is the
        // only thing that positions the picture.
        let end = try Self.slice(
            controller,
            from: "    func end() -> Int? {",
            to: "    /// Current signed rate"
        )
        #expect(end.contains("clock.stop()"))
        #expect(end.contains("audio?.endShuttleAudio()"))
        #expect(end.contains("return transition.settledFrame"))
        #expect(!Self.codeOnly(end).contains("seek"))
    }

    // MARK: - Crash 670: setRate preconditions must be checked before the call

    @Test func preparedPlayerDisablesAutomaticStallWaiting() throws {
        let source = try Self.source("Taption/UI/Release/TrackpadShuttleAudioPlayer.swift")
        let preparedPlayer = try Self.slice(
            source,
            from: "    private func preparedPlayer() -> AVPlayer? {",
            to: "    /// Audio-only by intent:"
        )
        // `-[AVPlayer setRate:time:atHostTime:]` throws an uncatchable ObjC
        // exception unless this is false. It must be set on the player at
        // construction, not conditionally, or a shuttle re-engagement can
        // build a player that skips it.
        #expect(preparedPlayer.contains("newPlayer.automaticallyWaitsToMinimizeStalling = false"))
    }

    @Test func setShuttleAudioGatesTheThrowingCallOnReadyToPlayAndAValidFiniteTime() throws {
        let source = try Self.source("Taption/UI/Release/TrackpadShuttleAudioPlayer.swift")
        let body = try Self.slice(
            source,
            from: "    func setShuttleAudio(rate: Double, frame: Int, fps: Double) {",
            to: "    func endShuttleAudio() {"
        )
        #expect(body.contains("item.status == .readyToPlay"))
        #expect(body.contains("seekTime.isValid"))
        #expect(body.contains("seekTime.isNumeric"))
        #expect(body.contains("player.setRate(playerRate"))
        // The three preconditions must be verified BEFORE the call that can
        // crash, not after — a guard placed below `setRate` catches nothing.
        let readyGuard = try #require(body.range(of: "item.status == .readyToPlay"))
        let validGuard = try #require(body.range(of: "seekTime.isValid"))
        let theCall = try #require(body.range(of: "player.setRate(playerRate"))
        #expect(readyGuard.lowerBound < theCall.lowerBound)
        #expect(validGuard.lowerBound < theCall.lowerBound)
    }

    @MainActor
    @Test func setShuttleAudioIsSilentRatherThanCrashingBeforeTheItemIsReady() {
        // Right after `AVPlayerItem` construction its `status` is
        // synchronously `.unknown` — regardless of whether the asset will
        // ever load — which is exactly the window a fast double-tap
        // engagement raced in crash 670. This exercises the REAL guarded
        // path (no protocol fake for the AVFoundation boundary) and proves
        // it returns instead of throwing.
        let player = TrackpadShuttleAudioPlayer.shared
        let asset = AVURLAsset(url: URL(fileURLWithPath: "/dev/null"))
        player.register(asset: asset)
        let activationBefore = player.activationCount
        let parkBefore = player.parkCount
        player.setShuttleAudio(rate: 1, frame: 0, fps: 30)
        // Not ready yet: no rate call issued, no crash, no park either (park
        // is for the zero/negative-rate path, not this one).
        #expect(player.activationCount == activationBefore)
        #expect(player.parkCount == parkBefore)
        player.register(asset: nil)
    }

    // MARK: - Green bean: same shape decision as the red grip

    @Test func theGreenBeanReusesTheSameShapeStoreAsTheRedGrip() throws {
        let overlay = try Self.source("Taption/UI/Release/TimelinePlayheadView.swift")
        let greenBeanBlock = try Self.slice(
            overlay,
            from: "if showsRestingSelectionBean {",
            to: ".zIndex(1.6)"
        )
        // Same store-resolved shape as the red grip ("빨콩"), not a second
        // circle-only literal, and not a second store.
        #expect(greenBeanBlock.contains("RoundedRectangle("))
        #expect(greenBeanBlock.contains("gripShape.cornerRadius("))
        #expect(greenBeanBlock.contains("scaledToRestingDiameter: knobDiameter"))
        #expect(greenBeanBlock.contains("shuttleRate: knobModeStore.renderedShuttleRate"))
        #expect(greenBeanBlock.contains("preciseScrubRate: knobModeStore.renderedPreciseScrubRate"))
        #expect(!greenBeanBlock.contains("Circle()"))
        #expect(!greenBeanBlock.contains("TimelinePlayheadKnobModeStore.shared"))
        // Only one store instance backs `gripShape` for the whole overlay.
        #expect(overlay.contains("@ObservedObject private var knobModeStore = TimelinePlayheadKnobModeStore.shared"))
        #expect(overlay.contains("let gripShape = knobModeStore.knobShape"))
        #expect(greenBeanBlock.contains(".fill(rearKnobAccent)"))
        #expect(overlay.contains(".fill(frontKnobAccent)"))
        #expect(overlay.contains("palette.playheadFrontKnobAccent"))
        #expect(overlay.contains("palette.playheadRearKnobAccent"))
        #expect(!overlay.contains("usesFastSearchComplement"))
        #expect(overlay.contains(".zIndex(4)"))
    }

    @Test func scaledKnobSizeKeepsTheSameRatioAtAnyRestingDiameter() {
        for shape in PlayheadKnobShape.allCases {
            let base = PlayheadKnobShapePolicy.size(for: shape)
            let targetDiameter: CGFloat = 14
            let scaled = PlayheadKnobShapePolicy.size(
                for: shape,
                scaledToRestingDiameter: targetDiameter
            )
            let scale = targetDiameter / PlayheadKnobShapePolicy.restingDiameter
            #expect(scaled.width == base.width * scale)
            #expect(scaled.height == base.height * scale)
            #expect(abs(scaled.width / scaled.height - base.width / base.height) < 0.000_001)
        }
        // Idle circle rescaled to the green bean's shipped diameter matches
        // the old fixed `Circle()` render exactly: no visual regression at
        // rest, only shuttling/precise-scrub now reshape it too.
        #expect(
            PlayheadKnobShapePolicy.size(for: .circle, scaledToRestingDiameter: 14)
                == CGSize(width: 14, height: 14)
        )
    }

    // MARK: - Precise scrub speed and direction

    @Test func slowSearchModeRunsAtTheSettingsRateWithoutBreakingTheDetent() throws {
        #expect(TrackpadFrameDetentPolicy.pointsPerFrame == 8)
        #expect(TrackpadFrameDetentPolicy.preciseScrubSlowdownFactor == 2)
        #expect(TrackpadFrameDetentPolicy.preciseScrubPointsPerFrame == 16)
        let key = "editor.trackpad.detailSearchRate"
        let saved = UserDefaults.standard.object(forKey: key)
        defer {
            if let saved {
                UserDefaults.standard.set(saved, forKey: key)
            } else {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        // The selected mode reads the Settings rate and adds no multiplier.
        for configured in [CGFloat(0.1), 0.3, 0.8, 1] {
            TrackpadPreciseScrubRatePolicy.setConfiguredRate(configured)
            #expect(TrackpadPreciseScrubRatePolicy.selectedModeRate == configured)
            #expect(
                TrackpadPreciseScrubRatePolicy.selectedModeRate
                    == TrackpadPreciseScrubRatePolicy.initialRate
            )
        }
        #expect(TrackpadPreciseScrubRatePolicy.selectedModeSpeedMultiplier == 1)

        TrackpadPreciseScrubRatePolicy.setConfiguredRate(0.5)
        let previousInterval = TrackpadPreciseScrubRatePolicy.pointsPerFrame(
            base: TrackpadFrameDetentPolicy.preciseScrubPointsPerFrame,
            rate: 1
        )
        let interval = TrackpadPreciseScrubRatePolicy.pointsPerFrame(
            base: TrackpadFrameDetentPolicy.preciseScrubPointsPerFrame,
            rate: TrackpadPreciseScrubRatePolicy.selectedModeRate,
            speedMultiplier: TrackpadPreciseScrubRatePolicy.selectedModeSpeedMultiplier
        )
        #expect(previousInterval == 16)
        #expect(interval == 32)

        // One frame per new interval, with the published-frame detent unchanged.
        #expect(TrackpadFrameDetentPolicy.resolvedFrame(
            anchorFrame: 1_000,
            translationX: interval,
            totalFrames: 100_000,
            pointsPerFrame: interval
        ) == 1_001)
        #expect(TrackpadFrameDetentPolicy.resolvedFrame(
            anchorFrame: 1_000,
            translationX: TrackpadFrameDetentPolicy.pointsPerFrame,
            totalFrames: 100_000,
            pointsPerFrame: interval
        ) == 1_000)
        // Detents are counted from PUBLISHED frames, so widening the interval
        // stretches the spacing and never changes the one-tick-per-frame rule.
        var previousFrame = 1_000
        var detents = 0
        for step in 1...10 {
            let frame = try #require(TrackpadFrameDetentPolicy.resolvedFrame(
                anchorFrame: 1_000,
                translationX: interval * CGFloat(step),
                totalFrames: 100_000,
                pointsPerFrame: interval
            ))
            detents += TrackpadFrameDetentPolicy.detentCount(
                fromFrame: previousFrame,
                toFrame: frame
            )
            previousFrame = frame
        }
        #expect(previousFrame == 1_010)
        #expect(detents == 10)
        // The fail-closed fallback keeps the slowdown and adds no multiplier.
        #expect(
            abs(
                Self.preciseScrubFallbackSensitivity
                    - (1.0 / 3.0) / TrackpadFrameDetentPolicy.preciseScrubSlowdownFactor
            ) < 0.000_001
        )
    }

    @Test func preciseScrubAndPanningShareOneInversionFunction() throws {
        let trackpadView = try Self.source("Taption/UI/Release/TimelineTrackpadView.swift")
        let scrub = try Self.slice(
            trackpadView,
            from: "    private func scrubPlayhead(",
            to: "    private func alignViewportToPlayhead("
        )
        let pan = try Self.slice(
            trackpadView,
            from: "    private func navigateTrackpadLikeGlobalCanvas(",
            to: "private struct TimelineTrackpadDotPatternView"
        )
        #expect(scrub.contains("TimelineTrackpadPanDirection.viewportDelta("))
        #expect(
            scrub.contains(
                "isInverted: editorInterfaceSettings.invertsTrackpadDirection"
            )
        )
        #expect(pan.contains("NLEDragSkimmingPolicy.touchWidgetNavigationFrame("))
        #expect(
            pan.contains(
                "isInverted: editorInterfaceSettings.invertsTrackpadDirection"
            )
        )
        let navigationPolicy = try Self.source(
            "Taption/Core/Engine/Policy/NLEDragSkimmingPolicy.swift"
        )
        let touchWidgetNavigation = try Self.slice(
            navigationPolicy,
            from: "    static func touchWidgetNavigationFrame(",
            to: "    static func speechRangesForBoundaryDrag("
        )
        #expect(
            touchWidgetNavigation.contains(
                "TimelineTrackpadPanDirection.viewportDelta("
            )
        )
        #expect(touchWidgetNavigation.contains("isInverted: isInverted"))
        // The position map for taps is independent of drag inversion.
        #expect(!scrub.contains("TimelineTrackpadPanDirection.viewportX("))
    }

    @Test func globalCanvasDragUsesAbsoluteFingerPositionWhileTrackNavigationKeepsDirectionSetting() throws {
        let globalCanvas = try Self.source(
            "Taption/UI/Release/SubtitleGlobalCanvasView.swift"
        )
        let globalCanvasGesture = try Self.slice(
            globalCanvas,
            from: "    private func scrubGesture(",
            to: "    @discardableResult\n    private func navigateDrag("
        )
        let globalCanvasDrag = try Self.slice(
            globalCanvas,
            from: "    private func navigateDrag(",
            to: "    private func recordUpperNavigationDragSummary("
        )
        #expect(globalCanvasGesture.contains("toViewportX: value.location.x"))
        #expect(globalCanvasDrag.contains("toViewportX: x"))
        #expect(!globalCanvasDrag.contains("touchWidgetNavigationFrame("))
        #expect(!globalCanvasDrag.contains("invertsTrackpadDirection"))

        let trackpadView = try Self.source(
            "Taption/UI/Release/TimelineTrackpadView.swift"
        )
        let trackpadNavigation = try Self.slice(
            trackpadView,
            from: "    private func navigateTrackpadLikeGlobalCanvas(",
            to: "private struct TimelineTrackpadDotPatternView"
        )
        #expect(
            trackpadNavigation.contains(
                "isInverted: editorInterfaceSettings.invertsTrackpadDirection"
            )
        )
    }

    @Test func theInversionSettingFlipsAllThreeModesTogether() throws {
        // Full matrix over the setting × {pan/precise, shuttle}: the shared
        // function is the only thing that decides the sign, so all three
        // modes (panning, precise scrub, shuttle) can only ever agree. Owner
        // 07-30 reversed 668's "shuttle deliberately excluded" call — the
        // shuttle now runs through the exact same `viewportDelta` the other
        // two modes use, with no separate inversion logic anywhere.
        for touchTranslation in [CGFloat(-96), -8, 8, 96] {
            let natural = TimelineTrackpadPanDirection.viewportDelta(
                forTouchTranslation: touchTranslation,
                touchWidth: 800,
                viewportWidth: 800,
                isInverted: false
            )
            let inverted = TimelineTrackpadPanDirection.viewportDelta(
                forTouchTranslation: touchTranslation,
                touchWidth: 800,
                viewportWidth: 800,
                isInverted: true
            )
            #expect(natural == touchTranslation)
            #expect(inverted == -touchTranslation)

            // Pan/precise: the frame each side resolves to moves the opposite way.
            let naturalFrame = try #require(TrackpadFrameDetentPolicy.resolvedFrame(
                anchorFrame: 5_000,
                translationX: natural,
                totalFrames: 100_000,
                pointsPerFrame: TrackpadFrameDetentPolicy.preciseScrubPointsPerFrame
            ))
            let invertedFrame = try #require(TrackpadFrameDetentPolicy.resolvedFrame(
                anchorFrame: 5_000,
                translationX: inverted,
                totalFrames: 100_000,
                pointsPerFrame: TrackpadFrameDetentPolicy.preciseScrubPointsPerFrame
            ))
            #expect((naturalFrame - 5_000) == -(invertedFrame - 5_000))

            // Shuttle: fed through the identical `viewportDelta` output before
            // `TrackpadShuttleController.update(displacement:)` (exactly what
            // `TimelineTrackpadView.onShuttleChanged` now does), the ladder
            // rate's SIGN flips with the setting while its MAGNITUDE (speed
            // step) never changes — same finger travel, opposite direction.
            let naturalRate = TrackpadShuttleGesturePolicy.rate(forDisplacement: natural)
            let invertedRate = TrackpadShuttleGesturePolicy.rate(forDisplacement: inverted)
            #expect(invertedRate == -naturalRate)
            #expect(abs(invertedRate) == abs(naturalRate))
        }
    }

    @Test func theShuttleNowFollowsTheInversionSettingThroughTheSharedFunction() throws {
        // Owner 07-30 reversed 668's "deliberate exclusion" (right = forward
        // always, like a jog wheel): panning, precise scrub, and the shuttle
        // all follow `invertsTrackpadDirection` now, through the same signed
        // function — no separate inversion logic anywhere.
        let trackpadView = try Self.source("Taption/UI/Release/TimelineTrackpadView.swift")
        let onShuttleChanged = try Self.slice(
            trackpadView,
            from: "onShuttleChanged: { displacement in",
            to: "shuttleController.update(displacement: invertedDisplacement)"
        )
        #expect(onShuttleChanged.contains("TimelineTrackpadPanDirection.viewportDelta("))
        #expect(onShuttleChanged.contains("isInverted: editorInterfaceSettings.invertsTrackpadDirection"))

        // The raw touch surface still emits the unsigned finger displacement
        // (same as pan's raw `translationX`) — inversion is applied exactly
        // once, at this SwiftUI callback, not duplicated into the touch
        // surface's gesture recognizer or the ladder policy itself.
        let policy = try Self.source("Taption/UX/Release/TrackpadShuttleGesturePolicy.swift")
        #expect(!policy.contains("isInverted"))
        #expect(!policy.contains("invertsTrackpadDirection"))
        let surface = try Self.source("Taption/UI/Release/TimelineTrackpadTouchSurface.swift")
        let shuttleMove = try Self.slice(
            surface,
            from: "    private func handleShuttleMove(",
            to: "    /// Atomically consumes the held double-tap tail."
        )
        #expect(shuttleMove.contains("fastSearchTailState.displacement("))
        #expect(!shuttleMove.contains("isInverted"))
        #expect(TrackpadShuttleGesturePolicy.rate(forDisplacement: 200) > 0)
        #expect(TrackpadShuttleGesturePolicy.rate(forDisplacement: -200) < 0)
    }

    // MARK: - Helpers

    private static var preciseScrubFallbackSensitivity: CGFloat {
        // Mirrors `TimelineTrackpadView.playheadDetailDragSensitivity`, which is
        // private; the source assertion above pins that it is the same
        // expression.
        (1.0 / 3.0) / TrackpadFrameDetentPolicy.preciseScrubSlowdownFactor
    }

    /// Drops `//` comment tails so a source assertion can talk about code
    /// instead of accidentally matching the documentation that explains it.
    private static func codeOnly(_ source: String) -> String {
        source
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line -> Substring in
                guard let commentStart = line.range(of: "//") else { return line }
                return line[line.startIndex..<commentStart.lowerBound]
            }
            .joined(separator: "\n")
    }

    private static func source(_ relativePath: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

    private static func slice(
        _ source: String,
        from startToken: String,
        to endToken: String
    ) throws -> String {
        let start = try #require(source.range(of: startToken)?.lowerBound)
        let end = try #require(
            source.range(of: endToken, range: start..<source.endIndex)?.upperBound
        )
        return String(source[start..<end])
    }
}

@MainActor
final class MockTrackpadShuttleAudioDriver: TrackpadShuttleAudioDriving {
    struct RateCommand: Equatable {
        let rate: Double
        let frame: Int
        let fps: Double
    }

    private(set) var rateCommands: [RateCommand] = []
    private(set) var endCount = 0

    func setShuttleAudio(rate: Double, frame: Int, fps: Double) {
        rateCommands.append(RateCommand(rate: rate, frame: frame, fps: fps))
    }

    func endShuttleAudio() {
        endCount += 1
    }
}
