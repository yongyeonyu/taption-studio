import Foundation
import Testing
@testable import Taption

/// The catalog is the only place a step is declared, so these checks are what keeps a
/// new entry honest: its copy exists in both authored languages, its preview is a real
/// spec, it says where it points, and a hands-on step knows when it is done.
struct HelpTourCatalogTests {
    private let languages: [HelpLanguage] = [.english, .korean]

    private func authored(_ key: String, in language: HelpLanguage) -> Bool {
        let value = AppUILocalization(language: language).text(key: key, source: "")
        return !value.isEmpty && value != key
    }

    @Test func stepIDsAreUniqueWithinEachTutorial() {
        for steps in [HelpTourCatalog.coreTour, HelpTourCatalog.practice] {
            let ids = steps.map(\.id)
            #expect(Set(ids).count == ids.count, "\(ids)")
        }
        // A core-tour step and a practice step may not share an id either: `step(_:)` finds one.
        let all = HelpTourCatalog.all.map(\.id)
        #expect(Set(all).count == all.count)
    }

    @Test func stepsThatMoveThePlayheadStartInNormalSearchMode() throws {
        for id in ["scrub", "slowSearch", "fastSearch", "keyboardScrub"] {
            #expect(try #require(HelpTourCatalog.step(id)).startsInNormalSearchMode, "\(id)")
        }
        // The speed step does not move the playhead, so it keeps the mode it finds.
        #expect(try !#require(HelpTourCatalog.step("playbackSpeed")).startsInNormalSearchMode)
    }

    @Test func everyStepHasAuthoredCopyInEnglishAndKorean() {
        for step in HelpTourCatalog.all {
            for language in languages {
                #expect(authored(step.headlineKey, in: language), "\(step.id) \(language.rawValue) \(step.headlineKey)")
                #expect(authored(step.detailKey, in: language), "\(step.id) \(language.rawValue) \(step.detailKey)")
                #expect(authored(step.phoneDetailKey, in: language), "\(step.id) \(language.rawValue) \(step.phoneDetailKey)")
            }
        }
    }

    /// The keys the overlays read today are the ones that have always been in the catalog.
    @Test func copyKeysKeepTheirHistoricalPrefixes() {
        for step in HelpTourCatalog.coreTour {
            #expect(step.headlineKey == "help.tutorial.core.\(step.id).title")
            #expect(step.detailKey == "help.tutorial.core.\(step.id).body")
        }
        for step in HelpTourCatalog.practice {
            #expect(step.headlineKey == "help.practice.\(step.id).what")
            #expect(step.detailKey == "help.practice.\(step.id).point")
        }
    }

    /// A do step may go without a preview (a button or timeline step with no gesture
    /// animation), but a preview it names must exist.
    @Test func doStepsPreviewAKnownGestureSpecAndTellStepsPreviewNothing() throws {
        for step in HelpTourCatalog.all {
            switch step.kind {
            case .do:
                if let specID = step.previewSpecID {
                    #expect(HelpGestureSpecCatalog.spec(for: specID) != nil, "\(step.id) \(specID)")
                }
            case .tell:
                #expect(step.previewSpecID == nil, "\(step.id)")
            }
        }
    }

    @Test func anchorsAreListedOrExplicitlyNone() {
        for step in HelpTourCatalog.all {
            switch step.anchors {
            case .none:
                #expect(step.anchors.regions.isEmpty, "\(step.id)")
            case .regions(let regions):
                #expect(!regions.isEmpty, "\(step.id) lists no region: use .none for a centered card")
                #expect(Set(regions).count == regions.count, "\(step.id)")
            }
        }
        // Only the two cards that bracket the tour are centered; every practice step points somewhere.
        #expect(HelpTourCatalog.coreTour.filter { $0.anchors == .none }.map(\.id) == ["welcome", "done"])
        #expect(HelpTourCatalog.practice.allSatisfy { $0.anchors != .none })
    }

    @Test func onlyTheHistoryStepHasPhoneCopy() throws {
        let phoneSteps = HelpTourCatalog.coreTour.filter(\.hasPhoneDetail)
        #expect(phoneSteps.map(\.id) == ["specialHistory"])
        let step = try #require(phoneSteps.first)
        #expect(step.phoneDetailKey == "help.tutorial.core.specialHistory.phoneBody")
        #expect(step.detailKey == "help.tutorial.core.specialHistory.body")
    }

    @Test func theSpecialButtonStepsEnterTheirTargetFromTheLeft() {
        #expect(HelpTourCatalog.coreTour.filter(\.prefersLeadingCard).map(\.id) == [
            "specialColumn", "zoomButtons", "zoomWindow", "specialSkip",
            "specialPlayRepeat", "specialMarkerSpeaker", "specialClipEdit", "specialHistory",
        ])
    }

    @Test func doStepsHaveARequirementAndTellStepsHaveNone() {
        for step in HelpTourCatalog.all {
            switch step.kind {
            case .do: #expect(step.requirement != nil, "\(step.id)")
            case .tell: #expect(step.requirement == nil, "\(step.id)")
            }
        }
    }

    /// The feature tour's order and anchors are what the Help screenshots and the device
    /// UI test walk; moving a step is a product decision, not a side effect of an edit.
    @Test func theCoreTourKeepsItsOrderAndAnchors() {
        let expected: [(String, [HelpCoreTutorialAnchor])] = [
            ("exampleRecent", [.recentExample]),
            ("exampleOpen", [.openProject]),
            ("welcome", []),
            ("playback", [.playbackTransport]),
            ("specialColumn", [.specialColumn]),
            ("zoomButtons", [.zoomIn, .zoomOut]),
            ("zoomWindow", [.zoomWindow, .zoomFit]),
            ("specialSkip", [.specialPrevious, .specialNext]),
            ("specialPlayRepeat", [.specialPlayback, .specialRepeat]),
            ("specialMarkerSpeaker", [.specialMarkerMemo, .specialSpeakerExpression]),
            ("specialClipEdit", [.specialClipReorder, .specialClipTransition]),
            ("specialHistory", [.specialUndo, .specialRedo]),
            ("clip", [.clipTimeline]),
            ("subtitleSegment", [.subtitleTrack]),
            ("subtitleText", [.subtitleTrack]),
            ("subtitleTiming", [.subtitleTrack]),
            ("splitMerge", [.clipTimeline]),
            ("generate", [.autoCaption]),
            ("done", []),
        ]
        #expect(HelpTourCatalog.coreTour.map(\.id) == expected.map(\.0))
        #expect(HelpTourCatalog.coreTour.map(\.anchors.regions) == expected.map(\.1))
        #expect(HelpTourCatalog.coreTour.allSatisfy { $0.kind == .tell })
    }

    @Test func thePracticeTutorialKeepsItsOrderAndGestures() {
        let expected: [(String, HelpPracticeResult.Kind?)] = [
            ("scrub", .scrub), ("slowSearch", .slowSearch), ("fastSearch", .fastShuttle),
            ("skipBoundary", nil), ("frameStep", nil),
            ("pinch", .pinch), ("zoomIn", nil), ("zoomOut", nil), ("zoomEightSeconds", nil), ("zoomFit", nil),
            ("sliceSubtitle", .slice), ("sliceClip", .slice), ("handleSlice", nil),
            ("scissorsTarget", nil), ("scissorsCut", nil), ("eraserTarget", nil), ("eraser", nil),
            ("undo", .twoFingerUndo), ("redo", .threeFingerRedo), ("alignBoundary", .twoFingerAlign), ("alignTiming", nil),
            ("play", nil), ("repeatPlayback", nil), ("playbackSpeed", nil), ("controlColumnMove", nil),
            ("subtitleMoveMode", nil), ("marker", nil), ("expression", nil),
            ("pencil", nil), ("keyboardScrub", .scrub), ("keyboardToolbar", nil),
            ("timelineSelect", nil), ("timelineTrim", nil), ("timelineHoldSelect", nil),
            ("clipReorder", nil), ("clipTransition", nil),
        ]
        #expect(HelpTourCatalog.practice.map(\.id) == expected.map(\.0))
        #expect(HelpTourCatalog.practice.map { $0.requirement?.gesture } == expected.map(\.1))
        #expect(HelpTourCatalog.practice.allSatisfy { $0.kind == .do })
    }

    /// Help lists the steps by chapter, so the practice list is grouped in chapter order
    /// and every chapter the touch widget teaches has at least one step.
    @Test func thePracticeTutorialIsGroupedByChapterInHelpOrder() {
        let chapters = HelpTourCatalog.practice.map(\.chapter)
        var seen: [HelpTourChapter] = []
        for chapter in chapters where seen.last != chapter {
            #expect(!seen.contains(chapter), "chapter \(chapter) appears twice")
            seen.append(chapter)
        }
        let order = HelpTourChapter.allCases
        #expect(seen == seen.sorted { order.firstIndex(of: $0)! < order.firstIndex(of: $1)! })
        #expect(seen == [.navigation, .zoom, .cutting, .history, .tools, .keyboard, .timeline])
    }

    /// The first start walks exactly the core six, in this order, each a real practice step.
    @Test func theFirstRunIsTheCoreSix() {
        #expect(HelpTourCatalog.firstRun.map(\.id) == ["scrub", "pinch", "sliceSubtitle", "undo", "pencil", "play"])
        #expect(HelpTourCatalog.firstRunIDs.allSatisfy { id in HelpTourCatalog.practice.contains { $0.id == id } })
    }

    /// A hardware keyboard drops only the software keyboard's steps; pad and phone see the rest.
    @Test func availabilityDropsTheSoftwareKeyboardStepsWithAHardwareKeyboard() {
        let all = HelpTourCatalog.practice
        let withHardware = HelpTourCatalog.available(all, isPad: true, hasHardwareKeyboard: true)
        #expect(withHardware.map(\.id) == all.filter { !$0.availability.needsSoftwareKeyboard }.map(\.id))
        #expect(HelpTourCatalog.available(all, isPad: true, hasHardwareKeyboard: false).count == all.count)
        #expect(HelpTourCatalog.available(all, isPad: false, hasHardwareKeyboard: false).count == all.count)
        let firstRun = HelpTourCatalog.available(HelpTourCatalog.firstRun, isPad: false, hasHardwareKeyboard: true)
        #expect(firstRun.map(\.id) == ["scrub", "pinch", "sliceSubtitle", "undo", "play"])
    }

    /// Every step that sets up a precondition names one that a later observation can meet.
    @Test func setupsNameTheirPrecondition() {
        for step in HelpTourCatalog.practice {
            if let setup = step.setup {
                #expect(!setup.name.isEmpty, "\(step.id)")
            }
            if let requirement = step.requirement {
                #expect(!requirement.result.name.isEmpty, "\(step.id)")
            }
        }
    }

    @Test func conditionsCombine() {
        let start = HelpPracticeObservation(subtitleCount: 3, clipCount: 1)
        var moreClips = start
        moreClips.clipCount = 2
        #expect(HelpTourCondition.either(.subtitleAdded, .clipAdded).holds(start, moreClips))
        #expect(!HelpTourCondition.both(.subtitleAdded, .clipAdded).holds(start, moreClips))
        #expect(!HelpTourCondition.either(.subtitleAdded, .clipAdded).holds(start, start))
    }

    /// The keyboard steps are the only ones a hardware keyboard makes meaningless.
    @Test func onlyTheKeyboardStepsNeedTheSoftwareKeyboard() {
        let needs = HelpTourCatalog.all.filter(\.availability.needsSoftwareKeyboard).map(\.id)
        #expect(needs == ["pencil", "keyboardScrub", "keyboardToolbar"])
        #expect(HelpTourCatalog.all.allSatisfy { $0.availability.pad && $0.availability.phone })
    }

    @Test func lookupFindsStepsByID() {
        #expect(HelpTourCatalog.step("pinch")?.chapter == .zoom)
        #expect(HelpTourCatalog.step("nothing") == nil)
    }

    /// Owner 2026-11-06: the start tour hands on to the first chapter and each chapter
    /// offers the next one this device can do.
    @Test func chaptersHandOnInHelpOrder() {
        let all = HelpTourCatalog.practice
        #expect(HelpTourCatalog.chapter(after: nil, in: all) == .navigation)
        #expect(HelpTourCatalog.chapter(after: .navigation, in: all) == .zoom)
        #expect(HelpTourCatalog.chapter(after: .tools, in: all) == .keyboard)
        #expect(HelpTourCatalog.chapter(after: .timeline, in: all) == nil)
        // A hardware keyboard drops the keyboard chapter, so tools hands on to timeline.
        let hardware = HelpTourCatalog.available(all, isPad: true, hasHardwareKeyboard: true)
        #expect(HelpTourCatalog.chapter(after: .tools, in: hardware) == .timeline)
    }

    /// Special `<<`/`>>` park the playhead mid-subtitle: the step counts the move, not the frame.
    @Test func skipBoundaryPassesOnASubtitleStep() throws {
        let step = try #require(HelpTourCatalog.step("skipBoundary"))
        let start = HelpPracticeObservation(playheadFrame: 140, subtitleBoundaries: [15, 205])
        var jumped = start
        jumped.playheadFrame = 170
        jumped.subtitleStepCount = 1
        #expect(step.isComplete(from: start, to: jumped, lastGesture: nil))
        var tapped = start
        tapped.playheadFrame = 205
        #expect(!step.isComplete(from: start, to: tapped, lastGesture: nil))
    }

    @Test func practiceCardCentresUnlessItWouldCoverTheTarget() {
        let screen = CGSize(width: 1000, height: 1400)
        let card = CGSize(width: 560, height: 200)
        let free = HelpPracticeCardPlacement.layout(
            container: screen, cardSize: card, topInset: 20,
            spotlight: CGRect(x: 800, y: 1100, width: 150, height: 150)
        )
        #expect(free.frame.midY == 700)
        #expect(free.side == .above)
        // Covering the centre: the card rests just above the target.
        let covered = HelpPracticeCardPlacement.layout(
            container: screen, cardSize: card, topInset: 20,
            spotlight: CGRect(x: 0, y: 650, width: 1000, height: 100)
        )
        #expect(covered.frame.maxY == 650 - HelpPracticeCardPlacement.targetGap)
        #expect(covered.side == .above)
        // A target high on the screen: the card rests just below it.
        let high = HelpPracticeCardPlacement.layout(
            container: screen, cardSize: card, topInset: 20,
            spotlight: CGRect(x: 0, y: 100, width: 1000, height: 600)
        )
        #expect(high.frame.minY == 700 + HelpPracticeCardPlacement.targetGap)
        #expect(high.side == .below)
        // No room on either side: the top band.
        let tall = HelpPracticeCardPlacement.layout(
            container: screen, cardSize: card, topInset: 20,
            spotlight: CGRect(x: 0, y: 200, width: 1000, height: 1100)
        )
        #expect(tall.frame.minY == 56)
    }
}
