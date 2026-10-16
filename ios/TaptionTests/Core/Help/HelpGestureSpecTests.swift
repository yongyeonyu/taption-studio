import CoreGraphics
import Foundation
import Testing
import TaptionCoreEngine
@testable import Taption

@MainActor
struct HelpGestureSpecTests {

    private static let iosRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent() // Help
        .deletingLastPathComponent() // Core
        .deletingLastPathComponent() // TaptionTests
        .deletingLastPathComponent() // ios

    private static let specs = HelpGestureSpecCatalog.all

    private func spec(_ id: String) throws -> HelpGestureSpec {
        try #require(HelpGestureSpecCatalog.spec(for: id))
    }

    // MARK: Coverage

    @Test func everyManifestGestureSpecIDHasASpec() throws {
        let manifest = try #require(HelpGuideManifestLoader.bundled)
        let used = Set(manifest.steps.compactMap(\.gestureSpecID))
        #expect(used.count >= 22)
        let known = Set(Self.specs.map(\.id))
        #expect(used.subtracting(known).isEmpty, "manifest ids without a spec: \(used.subtracting(known))")
        // Unused specs are the reference-only handle drag and the playback-menu move
        // (its manifest step was dropped after the specs were written).
        #expect(known.subtracting(used).isSubset(of: [HelpGestureSpecCatalog.handleDragID, "help-touch-widget-slide-19"]))
        #expect(used.contains("help-touch-widget-slide-11") && used.contains("help-touch-widget-slide-3"))
        #expect(Set(Self.specs.map(\.id)).count == Self.specs.count)
    }

    @Test func fingerCountsMatchTheGesture() throws {
        let counts: [String: Int] = [
            "help-touch-widget-slide-1": 1, "help-touch-widget-slide-2": 1,
            "help-touch-widget-slide-3": 1, "help-touch-widget-slide-4": 2,
            "help-touch-widget-slide-5": 2, "help-touch-widget-slide-11": 2,
            "help-touch-widget-slide-12": 2, "help-touch-widget-slide-13": 2,
            "help-touch-widget-slide-14": 3, HelpGestureSpecCatalog.handleDragID: 1
        ]
        for (id, count) in counts {
            #expect(try spec(id).maximumFingerCount == count, "\(id)")
        }
    }

    // MARK: Thresholds equal the engine constants

    /// The expected value of every threshold, written against the ENGINE
    /// constants (not `HelpGestureConstants`), so a spec that types a literal
    /// or a changed constant fails here.
    private func expected(_ id: HelpGestureThresholdID) -> Double? {
        typealias Gesture = TouchWidgetTrackpadGesturePolicy
        typealias Tap = TouchWidgetTrackpadTapPolicy
        switch id {
        case .slowSearchHoldSeconds: return TouchWidgetTrackpadLongPressPolicy.slowSearchActivationDuration
        case .slowSearchStationaryPoints: return Double(TouchWidgetTrackpadLongPressPolicy.maximumStationaryTravel)
        case .scrubPanPoints: return Double(Gesture.singleFingerPanTranslationThreshold)
        case .scrubHighVelocityPoints: return Double(Gesture.singleFingerPanHighVelocityThreshold)
        case .tapMaximumSeconds: return Gesture.presentationTapMaximumContactDuration
        case .tapMaximumTravelPoints: return Double(Gesture.singleFingerTapMaximumTravel)
        case .doubleTapSeconds: return Tap.doubleTapInterval
        case .doubleTapPoints: return Double(Tap.doubleTapMaximumDistance)
        case .shuttleDeadZonePoints: return Double(TouchWidgetTrackpadShuttlePolicy.engagementDeadZone)
        case .shuttleBandPoints: return Double(TouchWidgetTrackpadShuttlePolicy.stepBandWidth)
        case .shuttleMaximumRate: return Double(TouchWidgetTrackpadShuttlePolicy.defaultMaximumRate)
        case .shuttleMinimumSelectableRate: return Double(TouchWidgetTrackpadShuttlePolicy.minimumSelectableMaximumRate)
        case .slowSearchDefaultRate: return Double(TouchWidgetTrackpadPreciseScrubPolicy.defaultRate)
        case .multiFingerTapSeconds: return Tap.twoFingerTapMaximumDuration
        case .multiFingerTapTravelPoints: return Double(Tap.twoFingerTapMaximumCentroidTravel)
        case .twoFingerTapDistanceDeltaPoints: return Double(Tap.twoFingerTapMaximumDistanceDelta)
        case .pinchScaleRatio: return Double(Gesture.twoFingerPinchScaleThreshold)
        case .pinchDistancePoints: return Double(Gesture.twoFingerPinchDistanceThreshold)
        case .sliceMinimumTravelPoints: return Double(Gesture.twoFingerSliceTranslationThreshold)
        case .sliceVerticalDominanceRatio: return Double(Gesture.twoFingerSliceVerticalDominanceRatio)
        case .sliceMaximumScaleRatio: return Double(Gesture.twoFingerSliceMaximumScaleDelta)
        case .sliceCatchTravelPoints: return Double(SubtitleSegmentSliceGesture.playheadSliceSplitThreshold)
        case .slicePushTravelPoints: return Double(PlayheadSelectionBeanPolicy.deletePushTravel)
        case .sliceDeleteTravelPoints: return Double(SubtitleSegmentSliceGesture.playheadSliceDeleteThreshold)
        case .handleDwellSeconds: return PlayheadSliceTemporalDetentState.dwellDuration
        case .buttonToggleHoldSeconds: return 0.5 // literal in VideoTransportButton; source-scanned below
        case .buttonRepeatHoldSeconds: return 0.32 // literal in VideoTransportButton; source-scanned below
        case .buttonRepositionHoldSeconds: return WidgetRepositionGesturePolicy.activationHoldSeconds
        case .buttonRepositionSnapPoints: return Double(WidgetRepositionGesturePolicy.snapDistance)
        case .buttonRepositionMinimumTravelPoints: return Double(WidgetRepositionGesturePolicy.minimumTravel)
        }
    }

    @Test func everyThresholdIDHasAnExpectedConstant() {
        for id in HelpGestureThresholdID.allCases {
            #expect(expected(id) != nil, "\(id)")
        }
    }

    @Test func everySpecThresholdEqualsItsEngineConstant() {
        var checked = 0
        for spec in Self.specs {
            for threshold in spec.thresholds {
                let value = expected(threshold.id)
                #expect(value == threshold.value, "\(spec.id) \(threshold.id): \(threshold.value) vs \(String(describing: value))")
                checked += 1
            }
        }
        #expect(checked > 40)
    }

    @Test func deleteTravelIsCatchPlusPush() {
        // The two-finger rule: delete arms `push` points after the catch.
        #expect(
            SubtitleSegmentSliceGesture.playheadSliceDeleteThreshold
                == SubtitleSegmentSliceGesture.playheadSliceSplitThreshold
                + PlayheadSelectionBeanPolicy.deletePushTravel
        )
    }

    @Test func buttonHoldLiteralsStillMatchTheTransportButton() throws {
        let url = Self.iosRoot.appendingPathComponent("Taption/UI/Common/SharedEditorBottomMenuViews.swift")
        let source = try String(contentsOf: url, encoding: .utf8)
        #expect(source.contains("longPressToggle != nil ? 0.5 : 0.32"))
        #expect(HelpGestureConstants.buttonToggleHold == 0.5)
        #expect(HelpGestureConstants.buttonRepeatHold == 0.32)
    }

    // MARK: Numbers drive the animation

    @Test func slowSearchTimelineIsBuiltFromTheHoldConstant() throws {
        let spec = try spec("help-touch-widget-slide-2")
        let contact = try #require(spec.contacts.first)
        let ring = try #require(spec.holdRings.first)
        #expect(ring.duration == TouchWidgetTrackpadLongPressPolicy.slowSearchActivationDuration)
        #expect(ring.start == contact.down)
        #expect(abs(spec.phases[0].end - (contact.down + ring.duration)) < 1e-9)
        let zone = try #require(spec.zones.first)
        if case .circle(_, let radius) = zone.shape {
            #expect(radius == TouchWidgetTrackpadLongPressPolicy.maximumStationaryTravel)
        } else {
            Issue.record("slow search guide must be the stationary radius")
        }
        // The hold ring fills over exactly the constant, and reads complete after it.
        let frame = spec.frame(at: contact.down + ring.duration / 2)
        #expect(abs((frame.rings.first?.progress ?? 0) - 0.5) < 1e-9)
        #expect(spec.frame(at: contact.down + ring.duration + 0.01).rings.first?.isComplete == true)
    }

    @Test func fastShuttleSpeedComesFromTheShuttlePolicy() throws {
        let spec = try spec("help-touch-widget-slide-3")
        let series = try #require(spec.series.first { $0.id == .speed })
        let contact = try #require(spec.contacts.last)
        let end = try #require(contact.path.last)
        let start = try #require(contact.path.first)
        let displacement = end.point.x - start.point.x
        let expectedMaximum = TouchWidgetTrackpadShuttlePolicy.rate(
            forDisplacement: displacement,
            maximumRate: Double(TouchWidgetTrackpadShuttlePolicy.defaultMaximumRate)
        )
        #expect(series.value(at: end.t) == expectedMaximum)
        #expect(expectedMaximum == Double(TouchWidgetTrackpadShuttlePolicy.defaultMaximumRate))
        // Inside the dead zone nothing is engaged.
        let dragStart = spec.contacts.last!.path[1].t
        #expect(series.value(at: dragStart) == 0)
        // Double tap: second touch lands inside the window and the radius.
        let first = spec.contacts[0]
        let second = spec.contacts[1]
        #expect(second.down - first.down <= TouchWidgetTrackpadTapPolicy.doubleTapInterval)
        #expect(first.position(at: first.down).x == second.position(at: second.down).x)
    }

    @Test func tapGesturesRespectTheirOwnLimits() throws {
        typealias Tap = TouchWidgetTrackpadTapPolicy
        // Two-finger double tap (align): lifts within the window, taps short.
        let align = try spec("help-touch-widget-slide-5")
        let lifts = align.contacts.filter { $0.slot == 0 }.map(\.up).sorted()
        #expect(lifts.count == 2)
        #expect(lifts[1] - lifts[0] <= Tap.doubleTapInterval)
        for contact in align.contacts {
            #expect(contact.up - contact.down <= Tap.twoFingerTapMaximumDuration)
        }
        func centroid(_ first: Int, _ second: Int) -> CGPoint {
            let a = align.contacts[first].position(at: align.contacts[first].down)
            let b = align.contacts[second].position(at: align.contacts[second].down)
            return CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        }
        let centroids = [centroid(0, 1), centroid(2, 3)]
        #expect(hypot(centroids[0].x - centroids[1].x, centroids[0].y - centroids[1].y) <= Tap.doubleTapMaximumDistance)
        // Undo / redo taps stay inside the multi-finger tap limits.
        for id in ["help-touch-widget-slide-13", "help-touch-widget-slide-14"] {
            let tapSpec = try spec(id)
            for contact in tapSpec.contacts {
                #expect(contact.up - contact.down <= Tap.twoFingerTapMaximumDuration, "\(id)")
            }
        }
        let undo = try spec("help-touch-widget-slide-13")
        #expect(undo.holdRings.first?.duration == Tap.doubleTapInterval)
    }

    @Test func twoFingerSliceUsesPushAndHandleUsesTime() throws {
        for id in ["help-touch-widget-slide-11", "help-touch-widget-slide-12"] {
            let slice = try spec(id)
            #expect(slice.threshold(.slicePushTravelPoints) != nil, Comment(rawValue: id))
            #expect(slice.threshold(.sliceCatchTravelPoints) != nil, Comment(rawValue: id))
            #expect(slice.threshold(.handleDwellSeconds) == nil, "push rule must not carry the handle's time rule: \(id)")
            #expect(slice.holdRings.isEmpty, "two-finger slice has no dwell ring: \(id)")
        }
        let handle = try spec(HelpGestureSpecCatalog.handleDragID)
        #expect(handle.threshold(.handleDwellSeconds) == PlayheadSliceTemporalDetentState.dwellDuration)
        #expect(handle.threshold(.slicePushTravelPoints) == nil, "time rule must not carry the push rule")
        #expect(!handle.holdRings.isEmpty)
        for ring in handle.holdRings {
            #expect(ring.duration == PlayheadSliceTemporalDetentState.dwellDuration)
        }
    }

    @Test func sliceGuidesSitAtTheCatchAndPushTravel() throws {
        for (id, sign) in [("help-touch-widget-slide-11", CGFloat(1)), ("help-touch-widget-slide-12", CGFloat(-1))] {
            let slice = try spec(id)
            let contact = try #require(slice.contacts.first)
            let startY = try #require(contact.path.first).point.y
            var lineYs: [HelpGestureZoneRole: [CGFloat]] = [:]
            for zone in slice.zones {
                if case .horizontalLine(let y) = zone.shape { lineYs[zone.role, default: []].append(y) }
            }
            let catchOffset = (lineYs[.catchLine] ?? []).map { ($0 - startY) * sign }
            #expect(catchOffset.contains(SubtitleSegmentSliceGesture.playheadSliceSplitThreshold), Comment(rawValue: id))
            let pushOffset = (lineYs[.pushLine] ?? []).map { ($0 - startY) * sign }
            #expect(pushOffset == [SubtitleSegmentSliceGesture.playheadSliceDeleteThreshold], Comment(rawValue: id))
            let push = try #require(slice.threshold(.slicePushTravelPoints))
            #expect(CGFloat(push) == SubtitleSegmentSliceGesture.playheadSliceDeleteThreshold - SubtitleSegmentSliceGesture.playheadSliceSplitThreshold)
            // Bean: rests, approaches, is caught at the 50% midpoint, then arms.
            let state = try #require(slice.series.first { $0.id == .beanState })
            let times = slice.phases.map(\.keyTime)
            #expect(state.value(at: times[2]) == 2, "caught at 50%: \(id)")
            #expect(state.value(at: times[6]) == 3, "armed after the push: \(id)")
            let bean = try #require(slice.series.first { $0.id == .beanY })
            let midpoint = sign > 0 ? HelpGestureStageLayout.subtitleMidpointY : HelpGestureStageLayout.clipMidpointY
            #expect(CGFloat(bean.value(at: times[2])) == midpoint)
        }
    }

    // MARK: Timeline invariants

    @Test func phasesAreContiguousAndCoverTheWholeLoop() {
        for spec in Self.specs {
            #expect(!spec.phases.isEmpty, "\(spec.id)")
            #expect(spec.phases.first?.start == 0, "\(spec.id) starts at 0")
            #expect(abs((spec.phases.last?.end ?? -1) - spec.duration) < 1e-9, "\(spec.id) ends at the duration")
            for (index, phase) in spec.phases.enumerated() {
                #expect(phase.end > phase.start, "\(spec.id) phase \(index + 1) has positive length")
                if index > 0 {
                    #expect(abs(phase.start - spec.phases[index - 1].end) < 1e-9, "\(spec.id) phase \(index + 1) is contiguous")
                }
            }
        }
    }

    @Test func keyTimesFallInsideTheirPhase() {
        for spec in Self.specs {
            for (index, phase) in spec.phases.enumerated() {
                #expect(phase.keyTime >= phase.start && phase.keyTime <= phase.end)
                #expect(spec.phaseIndex(at: phase.keyTime) == index, "\(spec.id) phase \(index + 1)")
            }
        }
    }

    @Test func contactsRingsAndSeriesStayInsideTheLoop() {
        for spec in Self.specs {
            for contact in spec.contacts {
                #expect(contact.down >= 0 && contact.up <= spec.duration, "\(spec.id)")
                #expect(contact.up > contact.down, "\(spec.id)")
                #expect(contact.path.first!.t >= contact.down - 1e-9 && contact.path.last!.t <= contact.up + 1e-9, "\(spec.id) path inside the touch")
                #expect(contact.path.map(\.t) == contact.path.map(\.t).sorted(), "\(spec.id) path times ascend")
            }
            for series in spec.series {
                #expect(series.points.map(\.t) == series.points.map(\.t).sorted(), "\(spec.id) \(series.id)")
            }
            for zone in spec.zones { #expect(zone.from <= zone.to, "\(spec.id)") }
            for ripple in spec.ripples { #expect(ripple.time >= 0 && ripple.time <= spec.duration, "\(spec.id)") }
            for contact in spec.contacts {
                // A single finger slot is never down twice at once.
                let overlapping = spec.contacts.filter {
                    $0.slot == contact.slot && $0.down < contact.up && contact.down < $0.up
                }
                #expect(overlapping.count == 1, "\(spec.id) slot \(contact.slot)")
            }
        }
    }

    @Test func frameEvaluationFollowsTheScript() throws {
        let scrub = try spec("help-touch-widget-slide-1")
        #expect(scrub.frame(at: 0).fingers.isEmpty)
        let mid = scrub.frame(at: 1.0)
        #expect(mid.fingers.count == 1)
        #expect(mid.fingers[0].point.x > 100)
        #expect(scrub.frame(at: scrub.duration).fingers.isEmpty)
        // Clamping and non-finite input never crash.
        #expect(scrub.frame(at: -5).time == 0)
        #expect(scrub.frame(at: .infinity).time == 0)
        #expect(scrub.frame(at: 999).time == scrub.duration)
        // The playhead follows the finger.
        #expect(scrub.frame(at: 1.6).value(.playheadX) > scrub.frame(at: 0.5).value(.playheadX))
        let redo = try spec("help-touch-widget-slide-14")
        #expect(redo.frame(at: 0.5).fingers.count == 3)
    }

    @Test func halfSpeedClockRunsAtHalfTheRate() {
        var clock = HelpGesturePlaybackClock(duration: 4)
        clock.play(at: 100)
        #expect(clock.time(at: 101) == 1)
        clock.setRate(HelpGesturePlaybackClock.halfRate, at: 101)
        #expect(clock.isHalfSpeed)
        #expect(clock.time(at: 101) == 1)
        #expect(abs(clock.time(at: 103) - 2) < 1e-9, "two real seconds = one animation second at 0.5x")
        // Loops, pauses and seeks.
        clock.setRate(HelpGesturePlaybackClock.normalRate, at: 103)
        #expect(abs(clock.time(at: 106) - 1) < 1e-9, "wraps at the duration")
        clock.pause(at: 106)
        #expect(abs(clock.time(at: 500) - 1) < 1e-9)
        clock.seek(to: 3, at: 500)
        #expect(clock.time(at: 600) == 3)
        clock.seek(to: 99, at: 600)
        #expect(clock.time(at: 700) == 4)
    }

    // MARK: Copy

    private static func copy(_ language: HelpLanguage) -> HelpGuideCopy {
        HelpGuideCopy(localization: AppUILocalization(language: language))
    }

    private static func placeholders(in text: String) -> Set<String> {
        var found = Set<String>()
        var remaining = Substring(text)
        while let open = remaining.firstIndex(of: "{"), let close = remaining[open...].firstIndex(of: "}") {
            found.insert(String(remaining[open...close]))
            remaining = remaining[remaining.index(after: close)...]
        }
        return found
    }

    @Test func everySpecHasEnglishAndKoreanCopy() {
        for language in [HelpLanguage.english, .korean] {
            let copy = Self.copy(language)
            for spec in Self.specs {
                #expect(copy.text(spec.titleKey) != nil, "\(language) \(spec.titleKey)")
                #expect(copy.text(spec.noteKey) != nil, "\(language) \(spec.noteKey)")
                for index in spec.phases.indices {
                    #expect(copy.text(spec.phaseKey(index)) != nil, "\(language) \(spec.phaseKey(index))")
                }
                // No leftover `{...}` after the spec's own numbers are filled in.
                for index in spec.phases.indices {
                    let label = HelpGestureAnimationText.phaseLabel(spec, index, copy: copy)
                    #expect(Self.placeholders(in: label).isEmpty, "\(language) \(spec.id) phase \(index + 1): \(label)")
                }
            }
            for key in [
                "help.guidebook.gesture.ui.play", "help.guidebook.gesture.ui.pause",
                "help.guidebook.gesture.ui.halfSpeed", "help.guidebook.gesture.ui.position",
                "help.guidebook.gesture.ui.reducedMotion", "help.guidebook.gesture.ui.unit.points",
                "help.guidebook.gesture.ui.unit.seconds", "help.guidebook.gesture.ui.reference.header",
                "help.guidebook.gesture.ui.phase.a11y", "help.guidebook.gesture.ui.phase.value",
                "help.guidebook.gesture.ui.fingers.1", "help.guidebook.gesture.ui.fingers.2",
                "help.guidebook.gesture.ui.fingers.3", "help.guidebook.keyboard.a11y",
                "help.guidebook.keyboard.main", "help.guidebook.keyboard.modifier"
            ] {
                #expect(copy.text(key) != nil, "\(language) \(key)")
            }
        }
    }

    @Test func phaseLabelPlaceholdersMatchTheSpecValuesInBothLanguages() {
        for spec in Self.specs {
            for (index, phase) in spec.phases.enumerated() {
                let supplied = Set(phase.values.keys.map { "{\($0)}" })
                var seen: [Set<String>] = []
                for language in [HelpLanguage.english, .korean] {
                    let text = Self.copy(language).localization.text(key: spec.phaseKey(index), source: "")
                    let used = Self.placeholders(in: text)
                    #expect(used.isSubset(of: supplied), "\(language) \(spec.id) phase \(index + 1) uses \(used.subtracting(supplied))")
                    seen.append(used)
                }
                #expect(seen[0] == seen[1], "\(spec.id) phase \(index + 1): English and Korean use the same placeholders")
            }
        }
    }

    @Test func titlesAndNotesCarryNoHardCodedNumbers() {
        // Numbers live in the phases, where the spec fills them from constants.
        let allowed = "50%"
        for spec in Self.specs {
            for key in [spec.titleKey, spec.noteKey] {
                let text = Self.copy(.english).text(key) ?? ""
                let stripped = text.replacingOccurrences(of: allowed, with: "")
                #expect(stripped.rangeOfCharacter(from: .decimalDigits) == nil, "\(key): \(text)")
            }
        }
    }

    @Test func englishCopyNeverUsesColourNicknamesForTheHandle() {
        let copy = Self.copy(.english)
        for spec in Self.specs {
            var texts = [copy.text(spec.titleKey) ?? "", copy.text(spec.noteKey) ?? ""]
            texts += spec.phases.indices.map { HelpGestureAnimationText.phaseLabel(spec, $0, copy: copy) }
            for text in texts {
                for banned in ["green bean", "purple bean", "bean"] {
                    #expect(!text.lowercased().contains(banned), "\(spec.id): \(text)")
                }
            }
        }
        // The handle is always called the playhead handle.
        let handleText = (0..<8).map {
            HelpGestureAnimationText.phaseLabel(HelpGestureSpecCatalog.spec(for: HelpGestureSpecCatalog.handleDragID)!, $0, copy: copy)
        }.joined(separator: " ")
        #expect(handleText.contains("playhead handle"))
    }

    @Test func koreanCopyUsesTheApprovedHandleName() {
        let copy = Self.copy(.korean)
        let handle = HelpGestureSpecCatalog.spec(for: HelpGestureSpecCatalog.handleDragID)!
        #expect((copy.text(handle.titleKey) ?? "").contains("플레이헤드 손잡이"))
        for spec in Self.specs {
            var texts = [copy.text(spec.titleKey) ?? "", copy.text(spec.noteKey) ?? ""]
            texts += spec.phases.indices.map { HelpGestureAnimationText.phaseLabel(spec, $0, copy: copy) }
            for text in texts {
                for banned in ["콩", "핸들"] {
                    #expect(!text.contains(banned), "\(spec.id): \(text)")
                }
            }
        }
    }

    @Test func accessibilityDescriptionListsEveryLocalizedPhase() throws {
        let slice = try spec("help-touch-widget-slide-11")
        let copy = Self.copy(.english)
        let description = HelpGestureAnimationText.accessibilityDescription(slice, copy: copy)
        #expect(description.contains(copy.text(slice.titleKey) ?? "?"))
        for index in slice.phases.indices {
            #expect(description.contains(HelpGestureAnimationText.phaseLabel(slice, index, copy: copy)))
        }
        #expect(description.contains("34"), "the catch travel comes from the constant")
        #expect(description.contains("80"), "the push travel comes from the constant")
    }

    @Test func numberFormatTrimsTrailingZeros() {
        #expect(HelpGestureNumberFormat.string(0.18) == "0.18")
        #expect(HelpGestureNumberFormat.string(12) == "12")
        #expect(HelpGestureNumberFormat.string(1.8) == "1.8")
        #expect(HelpGestureNumberFormat.string(0.5) == "0.5")
        #expect(HelpGestureNumberFormat.string(20.8) == "20.8")
        #expect(HelpGestureNumberFormat.string(.nan) == "0")
    }
}
