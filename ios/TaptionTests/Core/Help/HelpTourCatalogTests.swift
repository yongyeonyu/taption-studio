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

    @Test func everyStepHasAuthoredCopyInEnglishAndKorean() {
        for step in HelpTourCatalog.all {
            for language in languages {
                #expect(authored(step.headlineKey, in: language), "\(step.id) \(language.rawValue) \(step.headlineKey)")
                #expect(authored(step.detailKey, in: language), "\(step.id) \(language.rawValue) \(step.detailKey)")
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

    @Test func doStepsPreviewAKnownGestureSpecAndTellStepsPreviewNothing() throws {
        for step in HelpTourCatalog.all {
            switch step.kind {
            case .do:
                let specID = try #require(step.previewSpecID, "\(step.id)")
                #expect(HelpGestureSpecCatalog.spec(for: specID) != nil, "\(step.id) \(specID)")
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
            ("generate", [.bottomMenu]),
            ("done", []),
        ]
        #expect(HelpTourCatalog.coreTour.map(\.id) == expected.map(\.0))
        #expect(HelpTourCatalog.coreTour.map(\.anchors.regions) == expected.map(\.1))
        #expect(HelpTourCatalog.coreTour.allSatisfy { $0.kind == .tell })
    }

    @Test func thePracticeTutorialKeepsItsOrderAndGestures() {
        let expected: [(String, HelpPracticeResult.Kind?)] = [
            ("scrub", .scrub), ("slowSearch", .slowSearch), ("fastSearch", .fastShuttle), ("pinch", .pinch),
            ("sliceSubtitle", .slice), ("sliceClip", .slice), ("undo", .twoFingerUndo), ("redo", .threeFingerRedo),
            ("alignBoundary", .twoFingerAlign), ("handleSlice", nil),
            ("searchMode", nil), ("scissorsTarget", nil), ("scissorsCut", nil), ("eraser", nil),
            ("pencil", nil), ("keyboardScrub", .scrub),
        ]
        #expect(HelpTourCatalog.practice.map(\.id) == expected.map(\.0))
        #expect(HelpTourCatalog.practice.map { $0.requirement?.gesture } == expected.map(\.1))
        #expect(HelpTourCatalog.practice.allSatisfy { $0.kind == .do })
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
        #expect(needs == ["pencil", "keyboardScrub"])
        #expect(HelpTourCatalog.all.allSatisfy { $0.availability.pad && $0.availability.phone })
    }

    @Test func lookupFindsStepsByID() {
        #expect(HelpTourCatalog.step("pinch")?.chapter == .zoom)
        #expect(HelpTourCatalog.step("nothing") == nil)
    }
}
