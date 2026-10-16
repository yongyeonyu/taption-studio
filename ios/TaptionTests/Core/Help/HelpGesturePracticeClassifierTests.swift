import CoreGraphics
import Foundation
import Testing
import TaptionCoreEngine
@testable import Taption

@MainActor
struct HelpGesturePracticeClassifierTests {

    // MARK: Synthetic touch scripts

    private struct Touch {
        let id: Int
        /// (time, point) samples; the first is the touch-down, the last the lift.
        let samples: [(TimeInterval, CGPoint)]
    }

    /// Replays touches through the recorder exactly as the pad's UIKit collector
    /// would, returning the finished session.
    private func play(_ touches: [Touch]) throws -> HelpPracticeSession {
        struct Event {
            enum Kind { case began, moved, ended }
            let time: TimeInterval
            let kind: Kind
            let id: Int
            let point: CGPoint
        }
        var events: [Event] = []
        for touch in touches {
            for (index, sample) in touch.samples.enumerated() {
                let kind: Event.Kind = index == 0 ? .began : (index == touch.samples.count - 1 ? .ended : .moved)
                events.append(Event(time: sample.0, kind: kind, id: touch.id, point: sample.1))
            }
        }
        events.sort { $0.time < $1.time }
        var recorder = HelpPracticeSessionRecorder()
        var finished: HelpPracticeSession?
        for event in events {
            switch event.kind {
            case .began: recorder.touchBegan(id: event.id, at: event.point, time: event.time)
            case .moved: recorder.touchMoved(id: event.id, to: event.point, time: event.time)
            case .ended: finished = recorder.touchEnded(id: event.id, at: event.point, time: event.time) ?? finished
            }
        }
        return try #require(finished)
    }

    private func p(_ x: CGFloat, _ y: CGFloat = 100) -> CGPoint { CGPoint(x: x, y: y) }

    private func one(
        start: TimeInterval = 0,
        _ samples: [(TimeInterval, CGPoint)]
    ) -> Touch {
        Touch(id: 1, samples: samples.map { (start + $0.0, $0.1) })
    }

    private func classify(
        _ session: HelpPracticeSession,
        previous: HelpPracticePreviousTap? = nil
    ) throws -> HelpPracticeResult {
        try #require(HelpGesturePracticeClassifier.classify(session, now: session.endTime ?? 0, previous: previous))
    }

    // MARK: One finger

    @Test func quickShortTouchIsATap() throws {
        let session = try play([one([(0, p(50)), (0.1, p(52))])])
        let result = try classify(session)
        #expect(result.kind == .tap)
        #expect(result.detailID == "tap")
        #expect(result.isRecognized)
    }

    @Test func movingBeforeTheHoldTimeIsANormalScrub() throws {
        // 30 pt within 0.1 s: pan threshold 4.5 pt is crossed before 0.18 s.
        let session = try play([one([(0, p(50)), (0.05, p(60)), (0.1, p(80)), (0.5, p(200))])])
        let result = try classify(session)
        #expect(result.kind == .scrub)
        #expect(result.detailID == "scrub.fast")
        #expect(result.values["hold"] == TouchWidgetTrackpadLongPressPolicy.slowSearchActivationDuration)
        #expect((result.values["points"] ?? 0) >= 4.5)
    }

    @Test func holdingStillForTheHoldTimeArmsSlowSearch() throws {
        let hold = TouchWidgetTrackpadLongPressPolicy.slowSearchActivationDuration
        // Still for 0.4 s: the 0.18 s hold is reached.
        let held = try play([one([(0, p(50)), (0.4, p(51))])])
        #expect(try classify(held).detailID == "slowSearch.armed")
        // Just under the hold time is only a tap.
        let almost = try play([one([(0, p(50)), (hold - 0.02, p(50))])])
        #expect(try classify(almost).kind == .tap)
        // Exactly at the hold time arms it.
        let exact = try play([one([(0, p(50)), (hold, p(50))])])
        #expect(try classify(exact).kind == .slowSearch)
    }

    @Test func holdThenDragIsSlowSearchWithTheDraggedDistance() throws {
        let session = try play([one([(0, p(50)), (0.3, p(51)), (0.5, p(90)), (0.9, p(150))])])
        let result = try classify(session)
        #expect(result.detailID == "slowSearch.drag")
        #expect(abs((result.values["points"] ?? 0) - 100) < 1.5)
    }

    @Test func hitsOfTheHoldDeadZoneBoundaryFollowThePolicy() throws {
        let radius = TouchWidgetTrackpadLongPressPolicy.maximumStationaryTravel
        // Drift of 11 pt that lands exactly at the hold instant: still inside the
        // 12 pt zone, but earlier it crossed 4.5 pt, so it is a scrub.
        let early = try play([one([(0, p(50)), (0.1, p(50 + radius - 1))])])
        let result = try classify(early)
        let direct = TouchWidgetTrackpadGesturePolicy.singleFingerDecision(
            startPoint: p(50), currentPoint: p(50 + radius - 1), elapsedTime: 0.1
        )
        #expect(direct == .pan)
        #expect(result.kind == .scrub)
    }

    @Test func secondQuickTouchNearbyIsADoubleTap() throws {
        let first = try play([one([(0, p(50)), (0.08, p(50))])])
        let firstResult = try classify(first)
        let previous = HelpGesturePracticeClassifier.previousTap(after: first, result: firstResult)
        #expect(previous?.kind == .oneFinger)
        let second = try play([one(start: 0.25, [(0, p(60)), (0.08, p(60))])])
        let result = try classify(second, previous: previous)
        #expect(result.kind == .doubleTap)
        #expect(abs((result.values["seconds"] ?? 0) - 0.17) < 1e-6)
    }

    @Test func tooLateOrTooFarSecondTouchIsNotADoubleTap() throws {
        let first = try play([one([(0, p(50)), (0.08, p(50))])])
        let previous = HelpGesturePracticeClassifier.previousTap(after: first, result: try classify(first))
        let late = try play([one(start: 0.08 + 0.4, [(0, p(50)), (0.08, p(50))])])
        #expect(try classify(late, previous: previous).kind == .tap)
        let far = try play([one(start: 0.25, [(0, p(50 + TouchWidgetTrackpadTapPolicy.doubleTapMaximumDistance + 8)), (0.08, p(50 + TouchWidgetTrackpadTapPolicy.doubleTapMaximumDistance + 8))])])
        #expect(try classify(far, previous: previous).kind == .tap)
        // Exactly on the window edge still counts.
        let edge = try play([one(start: 0.08 + TouchWidgetTrackpadTapPolicy.doubleTapInterval, [(0, p(50)), (0.08, p(50))])])
        #expect(try classify(edge, previous: previous).kind == .doubleTap)
    }

    @Test func doubleTapHoldAndDragIsFastShuttleWithPolicyRate() throws {
        let first = try play([one([(0, p(50)), (0.08, p(50))])])
        let previous = HelpGesturePracticeClassifier.previousTap(after: first, result: try classify(first))
        for travel in [CGFloat(10), 30, 100, 232] {
            let second = try play([one(start: 0.2, [(0, p(50)), (0.3, p(50)), (0.6, p(50 + travel))])])
            let result = try classify(second, previous: previous)
            if travel < TouchWidgetTrackpadShuttlePolicy.engagementDeadZone {
                #expect(result.detailID == "fastShuttle.waiting", "travel \(travel)")
            } else {
                #expect(result.kind == .fastShuttle, "travel \(travel)")
                let expected = TouchWidgetTrackpadShuttlePolicy.rate(forDisplacement: travel)
                #expect(result.values["rate"] == abs(expected), "travel \(travel)")
            }
        }
    }

    // MARK: Two fingers

    private func two(
        start: TimeInterval = 0,
        duration: TimeInterval,
        from: (CGPoint, CGPoint),
        to: (CGPoint, CGPoint),
        steps: Int = 4
    ) -> [Touch] {
        func samples(_ a: CGPoint, _ b: CGPoint) -> [(TimeInterval, CGPoint)] {
            // The last position is repeated 10 ms later as the lift, like UIKit's
            // final move followed by touchesEnded.
            let path = (0...steps).map { index -> (TimeInterval, CGPoint) in
                let f = CGFloat(index) / CGFloat(steps)
                return (start + duration * Double(f), CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f))
            }
            return path + [(start + duration + 0.01, b)]
        }
        return [
            Touch(id: 1, samples: samples(from.0, to.0)),
            Touch(id: 2, samples: samples(from.1, to.1))
        ]
    }

    private let left = CGPoint(x: 150, y: 100)
    private let right = CGPoint(x: 210, y: 100)

    @Test func twoFingerTapIsUndoAndASecondNearbyTapAligns() throws {
        let tap = try play(two(duration: 0.12, from: (left, right), to: (left, right)))
        let result = try classify(tap)
        #expect(result.kind == .twoFingerUndo)
        let previous = HelpGesturePracticeClassifier.previousTap(after: tap, result: result)
        #expect(previous?.kind == .twoFingers)

        let near = try play(two(start: 0.12 + 0.2, duration: 0.1, from: (left, right), to: (left, right)))
        #expect(try classify(near, previous: previous).kind == .twoFingerAlign)

        let late = try play(two(start: 0.12 + 0.5, duration: 0.1, from: (left, right), to: (left, right)))
        #expect(try classify(late, previous: previous).kind == .twoFingerUndo)

        let far = CGPoint(x: 150, y: 100 + TouchWidgetTrackpadTapPolicy.doubleTapMaximumDistance + 20)
        let away = try play(two(start: 0.12 + 0.2, duration: 0.1, from: (far, CGPoint(x: 210, y: far.y)), to: (far, CGPoint(x: 210, y: far.y))))
        #expect(try classify(away, previous: previous).kind == .twoFingerUndo)
    }

    @Test func slowOrMovingTwoFingerContactIsNotATap() throws {
        let slow = try play(two(duration: TouchWidgetTrackpadTapPolicy.twoFingerTapMaximumDuration + 0.2, from: (left, right), to: (left, right)))
        #expect(try classify(slow).detailID == "no.twoFinger.slow")
        let limit = try play(two(duration: TouchWidgetTrackpadTapPolicy.twoFingerTapMaximumDuration - 0.011, from: (left, right), to: (left, right)))
        #expect(try classify(limit).kind == .twoFingerUndo)
        let drift = CGPoint(x: 0, y: 11)
        let moved = try play(two(
            duration: 0.2,
            from: (left, right),
            to: (CGPoint(x: left.x + drift.x, y: left.y + drift.y), CGPoint(x: right.x + drift.x, y: right.y + drift.y))
        ))
        let result = try classify(moved)
        #expect(result.kind == .notRecognized)
        #expect(result.detailID == "no.twoFinger.moved" || result.detailID == "no.slice.short")
    }

    @Test func twoFingerSliceStagesFollowTheBeanPolicy() throws {
        let catchTravel = SubtitleSegmentSliceGesture.playheadSliceSplitThreshold
        let push = PlayheadSelectionBeanPolicy.deletePushTravel
        let cases: [(CGFloat, String)] = [
            (catchTravel - 1, "approach"),
            (catchTravel, "caught"),
            (catchTravel + push - 1, "caught"),
            (catchTravel + push, "armed"),
            (catchTravel + push + 20, "armed")
        ]
        for (travel, stage) in cases {
            let down = try play(two(duration: 0.6, from: (left, right), to: (CGPoint(x: left.x, y: left.y + travel), CGPoint(x: right.x, y: right.y + travel))))
            let result = try classify(down)
            #expect(result.kind == .slice, "travel \(travel)")
            #expect(result.detailID == "slice.subtitle.\(stage)", "travel \(travel): \(result.detailID)")
            let up = try play(two(duration: 0.6, from: (left, right), to: (CGPoint(x: left.x, y: left.y - travel), CGPoint(x: right.x, y: right.y - travel))))
            #expect(try classify(up).detailID == "slice.clip.\(stage)", "travel \(travel)")
            // The classifier's stage equals the engine's own phase for that travel.
            let phase = PlayheadSelectionBeanPolicy.phase(travelPastMidpoint: travel - catchTravel, isDragging: true)
            switch phase {
            case .resting, .approaching: #expect(stage == "approach")
            case .magnetSnapped: #expect(stage == "caught")
            case .deleteArmed: #expect(stage == "armed")
            }
        }
    }

    @Test func slicePrerequisitesExplainWhyNot() throws {
        // Diagonal: too much sideways movement.
        let diagonal = try play(two(
            duration: 0.6, from: (left, right),
            to: (CGPoint(x: left.x + 40, y: left.y + 40), CGPoint(x: right.x + 40, y: right.y + 40))
        ))
        #expect(try classify(diagonal).detailID == "no.slice.angle")
        // Vertical but the fingers also spread: pinch-like.
        let spread = try play(two(
            duration: 0.6, from: (left, right),
            to: (CGPoint(x: left.x - 14, y: left.y + 40), CGPoint(x: right.x + 14, y: right.y + 40))
        ))
        let spreadResult = try classify(spread)
        #expect(spreadResult.kind != .slice, "spreading while sliding is not a slice")
        // A short vertical nudge: below the 14 pt slice threshold.
        let short = try play(two(
            duration: 0.6, from: (left, right),
            to: (CGPoint(x: left.x, y: left.y + 12), CGPoint(x: right.x, y: right.y + 12))
        ))
        #expect(try classify(short).detailID == "no.slice.short")
    }

    @Test func spreadAndPinchAreRecognised() throws {
        let spread = try play(two(duration: 0.5, from: (left, right), to: (CGPoint(x: 120, y: 100), CGPoint(x: 240, y: 100))))
        #expect(try classify(spread).detailID == "pinch.out")
        let pinch = try play(two(duration: 0.5, from: (CGPoint(x: 120, y: 100), CGPoint(x: 240, y: 100)), to: (left, right)))
        #expect(try classify(pinch).detailID == "pinch.in")
    }

    // MARK: Three fingers

    private func three(duration: TimeInterval, move: CGFloat = 0) -> [Touch] {
        let starts = [CGPoint(x: 140, y: 100), CGPoint(x: 180, y: 90), CGPoint(x: 220, y: 100)]
        return starts.enumerated().map { index, start in
            Touch(id: index + 1, samples: [
                (0, start), (duration / 2, CGPoint(x: start.x + move / 2, y: start.y)),
                (duration, CGPoint(x: start.x + move, y: start.y))
            ])
        }
    }

    @Test func threeFingerTapIsRedoOtherwiseExplained() throws {
        let tap = try classify(try play(three(duration: 0.12)))
        #expect(tap.kind == .threeFingerRedo)
        let slow = try classify(try play(three(duration: TouchWidgetTrackpadTapPolicy.twoFingerTapMaximumDuration + 0.3)))
        #expect(slow.detailID == "no.threeFinger.slow")
        let moved = try classify(try play(three(duration: 0.2, move: 25)))
        #expect(moved.detailID == "no.threeFinger.moved")
    }

    @Test func fourFingersAreNotUsed() throws {
        let touches = (0..<4).map { index in
            Touch(id: index + 1, samples: [(0, CGPoint(x: 100 + CGFloat(index) * 40, y: 100)), (0.1, CGPoint(x: 100 + CGFloat(index) * 40, y: 100))])
        }
        let result = try classify(try play(touches))
        #expect(result.detailID == "no.tooMany")
        #expect(result.values["count"] == 4)
    }

    // MARK: Live classification of an unfinished session

    @Test func anUnfinishedHoldShowsTheHoldLive() {
        let session = HelpPracticeSession(frames: [HelpPracticeFrame(time: 10, points: [CGPoint(x: 50, y: 50)])])
        let early = HelpGesturePracticeClassifier.classify(session, now: 10.05)
        #expect(early?.kind == .waiting)
        let reached = HelpGesturePracticeClassifier.classify(session, now: 10.0 + TouchWidgetTrackpadLongPressPolicy.slowSearchActivationDuration)
        #expect(reached?.detailID == "slowSearch.armed")
        #expect(HelpGesturePracticeClassifier.classify(HelpPracticeSession(frames: []), now: 0) == nil)
    }

    // MARK: Recorder

    @Test func recorderBuildsSessionsAndNeverMutatesAnything() throws {
        var recorder = HelpPracticeSessionRecorder()
        recorder.touchBegan(id: 1, at: p(10), time: 1.0)
        recorder.touchBegan(id: 2, at: p(50), time: 1.01)
        #expect(recorder.session?.peakTouchCount == 2)
        #expect(recorder.touchEnded(id: 1, at: p(10), time: 1.1) == nil)
        let finishedSession = recorder.touchEnded(id: 2, at: p(50), time: 1.12)
        let finished = try #require(finishedSession)
        #expect(finished.endTime == 1.12)
        #expect(finished.isFinished)
        // A new touch starts a fresh session.
        recorder.touchBegan(id: 3, at: p(5), time: 2)
        #expect(recorder.session?.frames.count == 1)
        recorder.cancel()
        #expect(recorder.session == nil)
        #expect(!recorder.isActive)
        // Unknown ids are ignored.
        recorder.touchMoved(id: 99, to: p(1), time: 3)
        #expect(recorder.touchEnded(id: 99, at: p(1), time: 3) == nil)
    }

    // MARK: Messages

    @Test func everyResultMessageIsAuthoredInEnglishAndKorean() throws {
        let ids = [
            "tap", "doubleTap", "scrub.fast", "slowSearch.armed", "slowSearch.drag", "fastShuttle",
            "fastShuttle.waiting", "twoFinger.undo", "twoFinger.align", "threeFinger.redo",
            "slice.subtitle.approach", "slice.subtitle.caught", "slice.subtitle.armed",
            "slice.clip.approach", "slice.clip.caught", "slice.clip.armed", "pinch.in", "pinch.out",
            "wait.single", "wait.two", "wait.three", "no.twoFinger.slow", "no.twoFinger.moved",
            "no.slice.short", "no.slice.angle", "no.slice.scale", "no.threeFinger.slow",
            "no.threeFinger.moved", "no.tooMany"
        ]
        // Every id a script above produced, with its real numbers filled in.
        let sessions: [HelpPracticeSession] = try [
            play([one([(0, p(50)), (0.1, p(51))])]),
            play([one([(0, p(50)), (0.05, p(60)), (0.1, p(80))])]),
            play([one([(0, p(50)), (0.4, p(51))])]),
            play(two(duration: 0.12, from: (left, right), to: (left, right))),
            play(two(duration: 0.6, from: (left, right), to: (CGPoint(x: 150, y: 150), CGPoint(x: 210, y: 150)))),
            play(three(duration: 0.1))
        ]
        for session in sessions {
            let result = try classify(session)
            #expect(ids.contains(result.detailID), Comment(rawValue: result.detailID))
        }
        for language in [HelpLanguage.english, .korean] {
            let copy = HelpGuideCopy(localization: AppUILocalization(language: language))
            for id in ids {
                let key = "help.guidebook.practice.result.\(id)"
                let template = copy.localization.text(key: key, source: "")
                #expect(template != key && !template.isEmpty, "\(language) \(key)")
            }
            for key in [
                "help.guidebook.practice.header", "help.guidebook.practice.hint",
                "help.guidebook.practice.idle", "help.guidebook.practice.reset",
                "help.guidebook.practice.a11y", "help.guidebook.practice.result.none"
            ] {
                #expect(copy.text(key) != nil, "\(language) \(key)")
            }
            // A real result resolves to a message with no placeholder left.
            let result = try classify(sessions[2])
            let message = copy.text(result.messageKey, replacements: result.replacements) ?? ""
            #expect(!message.isEmpty && !message.contains("{"), "\(language): \(message)")
            #expect(message.contains("0.18"), "the hold number comes from the policy constant")
        }
    }
}
