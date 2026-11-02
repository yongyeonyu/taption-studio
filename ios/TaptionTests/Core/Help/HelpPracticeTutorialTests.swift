import Foundation
import Testing
@testable import Taption

/// A step passes only for the asked action with a real result in the editor. The table
/// below has one row per hands-on step: the exact action that passes it and at least one
/// nearby action that must not. A new step without a row fails `everyStepIsInTheTable`.
struct HelpPracticeTutorialTests {
    private typealias Change = (inout HelpPracticeObservation) -> Void

    /// One action as the poll would see it: what changed since the start observation
    /// and which gesture the touch watch recognised last.
    private struct Action {
        let change: Change
        var gesture: HelpPracticeResult.Kind? = nil
    }

    private struct Row {
        let pass: Action
        let wrong: [Action]
    }

    private let start = HelpPracticeObservation(
        playheadFrame: 100, zoomScale: 1.5, subtitleCount: 3, subtitleBoundaries: [0, 10, 20, 30, 40, 50],
        subtitleContentSignature: 7, clipCount: 2, visibleClipCount: 2, clipOrder: ["a", "b"],
        transitionCount: 0, undoDepth: 2, redoDepth: 1, searchMode: "normal", sliceTarget: "clip",
        eraserTarget: "clip", selectedSubtitleID: "", markerCount: 0, controlColumnSide: "right",
        trackpadGestureCount: 4, editCount: 2, selectionActionCount: 1, isSelectionActionPending: false
    )

    // MARK: Building blocks

    /// The touch widget resolved `gesture` to the playhead and the editor changed as `then` says.
    private func widget(_ gesture: String, route: String = "canonical_playhead", then: @escaping Change) -> Change {
        { now in
            now.trackpadGestureCount += 1
            now.lastTrackpadGesture = gesture
            now.lastTrackpadRoute = route
            then(&now)
        }
    }

    private func edit(_ source: String, then: @escaping Change) -> Change {
        { now in
            now.editCount += 1
            now.lastEditSource = source
            then(&now)
        }
    }

    private let movedPlayhead: Change = { $0.playheadFrame = 123 }
    private let movedToBoundary: Change = { $0.playheadFrame = 20 }
    private let addedSubtitle: Change = { $0.subtitleCount += 1; $0.subtitleBoundaries.append(contentsOf: [60, 70]) }
    private let addedClip: Change = { $0.clipCount += 1; $0.visibleClipCount += 1; $0.clipOrder.append("c") }
    private let trimmed: Change = { $0.subtitleBoundaries[1] = 12 }

    private var table: [String: Row] {
        [
            "scrub": Row(
                pass: Action(change: widget("pan", then: movedPlayhead), gesture: .scrub),
                wrong: [
                    Action(change: widget("precise_scrub", then: movedPlayhead), gesture: .slowSearch),
                    // The playhead moved by a tap on the timeline: no widget gesture.
                    Action(change: movedPlayhead, gesture: .scrub),
                    Action(change: widget("pan", route: "suppressed_by_popup", then: movedPlayhead), gesture: .scrub),
                ]),
            "slowSearch": Row(
                pass: Action(change: widget("precise_scrub", then: movedPlayhead), gesture: .slowSearch),
                wrong: [
                    Action(change: widget("pan", then: movedPlayhead), gesture: .scrub),
                    Action(change: widget("precise_scrub", then: { _ in }), gesture: .slowSearch),
                ]),
            "fastSearch": Row(
                pass: Action(change: widget("shuttle", then: movedPlayhead), gesture: .fastShuttle),
                wrong: [Action(change: widget("pan", then: movedPlayhead), gesture: .scrub)]),
            "skipBoundary": Row(
                pass: Action(change: movedToBoundary),
                wrong: [
                    Action(change: movedPlayhead),
                    Action(change: widget("pan", then: movedToBoundary), gesture: .scrub),
                ]),
            "frameStep": Row(
                pass: Action(change: { $0.playheadFrame += 1 }),
                wrong: [Action(change: widget("pan", then: movedPlayhead), gesture: .scrub)]),
            "pinch": Row(
                pass: Action(change: widget("pinch", then: { $0.zoomScale = 3 }), gesture: .pinch),
                wrong: [
                    Action(change: { $0.zoomScale = 3 }, gesture: nil),
                    Action(change: widget("pinch", then: { _ in }), gesture: .pinch),
                ]),
            "zoomIn": Row(
                pass: Action(change: { $0.zoomScale = 3 }),
                wrong: [Action(change: { $0.zoomScale = 1.2 }), Action(change: widget("pinch", then: { $0.zoomScale = 3 }), gesture: .pinch)]),
            "zoomOut": Row(
                pass: Action(change: { $0.zoomScale = 1.2 }),
                wrong: [Action(change: { $0.zoomScale = 3 })]),
            "zoomWindow": Row(
                pass: Action(change: { $0.zoomScale = 6 }),
                wrong: [Action(change: { $0.zoomScale = 1 }), Action(change: widget("pinch", then: { $0.zoomScale = 6 }), gesture: .pinch)]),
            "zoomFit": Row(
                pass: Action(change: { $0.zoomScale = 1 }),
                wrong: [Action(change: { $0.zoomScale = 3 })]),
            "sliceSubtitle": Row(
                pass: Action(change: widget("two_finger_slice", then: edit("timeline_trackpad_two_finger", then: addedSubtitle)), gesture: .slice),
                wrong: [
                    Action(change: widget("two_finger_slice", then: edit("timeline_trackpad_two_finger", then: addedClip)), gesture: .slice),
                    Action(change: edit("transport_scissors", then: addedSubtitle), gesture: nil),
                    Action(change: edit("transport_scissors", then: addedSubtitle), gesture: .slice),
                ]),
            "sliceClip": Row(
                pass: Action(change: widget("two_finger_slice", then: edit("timeline_trackpad_two_finger", then: addedClip)), gesture: .slice),
                wrong: [
                    Action(change: widget("two_finger_slice", then: edit("timeline_trackpad_two_finger", then: addedSubtitle)), gesture: .slice),
                    Action(change: edit("transport_scissors", then: addedClip), gesture: nil),
                ]),
            "handleSlice": Row(
                pass: Action(change: edit("playhead_slice_handle", then: addedSubtitle)),
                wrong: [
                    Action(change: edit("transport_scissors", then: addedSubtitle)),
                    Action(change: widget("two_finger_slice", then: edit("timeline_trackpad_two_finger", then: addedSubtitle)), gesture: .slice),
                ]),
            "scissorsTarget": Row(
                pass: Action(change: { $0.sliceTarget = "subtitle" }),
                wrong: [Action(change: { $0.eraserTarget = "subtitle" })]),
            "scissorsCut": Row(
                pass: Action(change: edit("transport_scissors", then: addedSubtitle)),
                wrong: [
                    Action(change: edit("playhead_slice_handle", then: addedSubtitle)),
                    Action(change: edit("transport_scissors", then: { _ in })),
                ]),
            "eraserTarget": Row(
                pass: Action(change: { $0.eraserTarget = "subtitle" }),
                wrong: [Action(change: { $0.sliceTarget = "subtitle" })]),
            "eraser": Row(
                pass: Action(change: edit("transport_eraser_subtitle", then: { $0.subtitleCount -= 1 })),
                wrong: [
                    Action(change: edit("transport_scissors", then: { $0.subtitleCount -= 1 })),
                    Action(change: edit("transport_eraser_clip", then: { _ in })),
                ]),
            "undo": Row(
                pass: Action(change: { $0.undoDepth -= 1 }, gesture: .twoFingerUndo),
                wrong: [Action(change: { $0.undoDepth -= 1 }, gesture: .tap), Action(change: { $0.redoDepth -= 1 }, gesture: .twoFingerUndo)]),
            "redo": Row(
                pass: Action(change: { $0.redoDepth -= 1 }, gesture: .threeFingerRedo),
                wrong: [Action(change: { $0.redoDepth -= 1 }, gesture: .twoFingerUndo)]),
            "alignBoundary": Row(
                pass: Action(change: widget("two_finger_boundary_alignment", then: trimmed), gesture: .twoFingerAlign),
                wrong: [
                    Action(change: trimmed, gesture: .twoFingerAlign),
                    Action(change: widget("two_finger_boundary_alignment", then: trimmed), gesture: .twoFingerUndo),
                ]),
            "alignTiming": Row(
                pass: Action(change: trimmed),
                wrong: [
                    Action(change: widget("two_finger_boundary_alignment", then: trimmed), gesture: .twoFingerAlign),
                    Action(change: edit("transport_scissors", then: addedSubtitle)),
                ]),
            "play": Row(
                pass: Action(change: { $0.isPlaying = true }),
                wrong: [Action(change: { $0.isLoopPlaybackActive = true })]),
            "repeatPlayback": Row(
                pass: Action(change: { $0.isLoopPlaybackActive = true }),
                wrong: [Action(change: { $0.isPlaying = true })]),
            "searchMode": Row(
                pass: Action(change: { $0.searchMode = "precise" }),
                wrong: [Action(change: widget("precise_scrub", then: { $0.searchMode = "precise" }), gesture: .slowSearch)]),
            "controlColumnMove": Row(
                pass: Action(change: { $0.controlColumnSide = "left" }),
                wrong: [Action(change: { $0.repositionTarget = "controlColumn" })]),
            "subtitleMoveMode": Row(
                pass: Action(change: { $0.subtitleMoveModeActivationCount += 1; $0.subtitleBoundaries = [2, 12, 20, 30, 40, 50] }),
                wrong: [
                    Action(change: { $0.subtitleBoundaries = [2, 12, 20, 30, 40, 50] }),
                    Action(change: { $0.subtitleMoveModeActivationCount += 1 }),
                ]),
            "marker": Row(
                pass: Action(change: { $0.markerCount += 1 }),
                wrong: [Action(change: movedPlayhead)]),
            "expression": Row(
                pass: Action(change: { $0.subtitleContentSignature = 8 }),
                wrong: [Action(change: edit("transport_eraser_subtitle", then: { $0.subtitleContentSignature = 8; $0.subtitleCount -= 1 }))]),
            "lasso": Row(
                pass: Action(change: { $0.selectionActionCount += 1; $0.lastSelectionActionSource = "lasso_button"; $0.isSelectionActionPending = true }),
                wrong: [Action(change: { $0.selectionActionCount += 1; $0.lastSelectionActionSource = "timeline"; $0.isSelectionActionPending = true })]),
            "lassoResolve": Row(
                pass: Action(change: { $0.isSelectionActionPending = false; $0.subtitleCount -= 1 }),
                wrong: [
                    Action(change: { $0.isSelectionActionPending = false }),
                    Action(change: { $0.subtitleCount -= 1 }),
                ]),
            "pencil": Row(
                pass: Action(change: { $0.isKeyboardVisible = true }),
                wrong: [Action(change: widget("pan", then: { $0.isKeyboardVisible = true }), gesture: .scrub)]),
            "keyboardScrub": Row(
                pass: Action(change: widget("pan", then: { $0.isKeyboardVisible = true; $0.playheadFrame = 123 }), gesture: .scrub),
                wrong: [
                    Action(change: widget("pan", then: movedPlayhead), gesture: .scrub),
                    Action(change: { $0.isKeyboardVisible = true; $0.playheadFrame = 123 }, gesture: .scrub),
                ]),
            "keyboardToolbar": Row(
                pass: Action(change: { $0.isKeyboardVisible = true; $0.softwareKeyboardToolbarActionCount += 1 }),
                wrong: [Action(change: { $0.softwareKeyboardToolbarActionCount += 1 })]),
            "timelineSelect": Row(
                pass: Action(change: { $0.selectedSubtitleID = "s1" }),
                wrong: [Action(change: widget("pan", then: { $0.selectedSubtitleID = "s1" }), gesture: .scrub)]),
            "timelineTrim": Row(
                pass: Action(change: trimmed),
                wrong: [
                    Action(change: widget("two_finger_boundary_alignment", then: trimmed), gesture: .twoFingerAlign),
                    Action(change: edit("playhead_slice_handle", then: addedSubtitle)),
                ]),
            "timelineHoldSelect": Row(
                pass: Action(change: { $0.selectionActionCount += 1; $0.lastSelectionActionSource = "timeline"; $0.isSelectionActionPending = true }),
                wrong: [Action(change: { $0.selectionActionCount += 1; $0.lastSelectionActionSource = "lasso_button"; $0.isSelectionActionPending = true })]),
            "clipReorder": Row(
                pass: Action(change: { $0.clipOrder = ["b", "a"] }),
                wrong: [Action(change: addedClip)]),
            "clipTransition": Row(
                pass: Action(change: { $0.transitionCount += 1 }),
                wrong: [Action(change: { $0.clipOrder = ["b", "a"] })]),
        ]
    }

    private func step(_ id: String) throws -> HelpTourStep {
        try #require(HelpTourCatalog.step(id), "\(id)")
    }

    // MARK: Table

    @Test func everyStepIsInTheTable() {
        let ids = Set(HelpTourCatalog.practice.map(\.id))
        #expect(ids == Set(table.keys), "\(ids.symmetricDifference(table.keys))")
    }

    @Test func everyStepPassesForItsOwnActionOnly() throws {
        for (id, row) in table {
            let step = try step(id)
            // For a step with a setup, the start observation already satisfies it.
            var ready = start
            if step.setup != nil {
                ready.selectedSubtitleID = "s0"
                ready.isSelectionActionPending = true
            }
            var passed = ready
            row.pass.change(&passed)
            #expect(step.isComplete(from: ready, to: passed, lastGesture: row.pass.gesture), "\(id) should pass")
            // Nothing happening is never done.
            #expect(!step.isComplete(from: ready, to: ready, lastGesture: row.pass.gesture), "\(id) passed with no change")
            for (offset, wrong) in row.wrong.enumerated() {
                var other = ready
                wrong.change(&other)
                #expect(!step.isComplete(from: ready, to: other, lastGesture: wrong.gesture), "\(id) passed wrong action \(offset)")
            }
        }
    }

    @Test func setupsHoldOnlyWhenTheEditorIsReady() throws {
        var selected = start
        selected.selectedSubtitleID = "s0"
        #expect(try step("timelineTrim").setup?.holds(selected) == true)
        #expect(try step("timelineTrim").setup?.holds(start) == false)
        var pending = start
        pending.isSelectionActionPending = true
        #expect(try step("lassoResolve").setup?.holds(pending) == true)
        #expect(try step("lassoResolve").setup?.holds(start) == false)
        var oneClip = start
        oneClip.clipOrder = ["a"]
        #expect(try step("clipReorder").setup?.holds(start) == true)
        #expect(try step("clipReorder").setup?.holds(oneClip) == false)
    }

    // MARK: Wrong-action feedback

    /// A finger gesture that is not the step's gesture, or any finger gesture on a button
    /// step, is reported and never advances; taps on a button step are the expected act.
    @Test func wrongActionsAreTheOnesThatDoNotMatchTheStep() throws {
        #expect(HelpPracticeOverlay.isWrongAction(.slowSearch, for: try step("scrub")))
        #expect(!HelpPracticeOverlay.isWrongAction(.scrub, for: try step("scrub")))
        #expect(!HelpPracticeOverlay.isWrongAction(.waiting, for: try step("scrub")))
        #expect(!HelpPracticeOverlay.isWrongAction(.notRecognized, for: try step("scrub")))
        #expect(HelpPracticeOverlay.isWrongAction(.scrub, for: try step("play")))
        #expect(!HelpPracticeOverlay.isWrongAction(.tap, for: try step("play")))
        #expect(!HelpPracticeOverlay.isWrongAction(.doubleTap, for: try step("play")))
    }

    // MARK: Catalog shape

    @Test func stepsWithAPreviewAnimateFingers() throws {
        for step in HelpTourCatalog.practice {
            guard let specID = step.previewSpecID else { continue }
            let spec = try #require(HelpGestureSpecCatalog.spec(for: specID), "\(step.id)")
            #expect(spec.maximumFingerCount >= 1, "\(step.id)")
        }
    }

    /// Every finger gesture step previews its gesture; only button and timeline steps may go without.
    @Test func gestureStepsAlwaysHaveAPreview() {
        for step in HelpTourCatalog.practice where step.requirement?.gesture != nil {
            #expect(step.previewSpecID != nil, step.id)
        }
    }

    @Test func theAutomaticStartHappensOnce() throws {
        let defaults = try #require(UserDefaults(suiteName: "HelpPracticeStoreTests"))
        defaults.removePersistentDomain(forName: "HelpPracticeStoreTests")
        #expect(HelpPracticeStore.shouldAutoStart(defaults: defaults))
        HelpPracticeStore.markSeen(defaults: defaults)
        #expect(!HelpPracticeStore.shouldAutoStart(defaults: defaults))
    }

    /// A tell step has nothing to wait for, so it can never be reported done.
    @Test func tellStepsAreNeverComplete() throws {
        var moved = start
        moved.playheadFrame = 120
        #expect(try !step("welcome").isComplete(from: start, to: moved, lastGesture: .scrub))
    }

    // MARK: Ledger

    @Test func theLedgerNamesTheControlThatRequestedTheSelectionPopup() {
        let ledger = HelpPracticeSignalLedger()
        ledger.recordSelectionActionRequested()
        #expect(ledger.lastSelectionActionSource == "timeline")
        ledger.nextSelectionActionSource = "lasso_button"
        ledger.recordSelectionActionRequested()
        #expect(ledger.lastSelectionActionSource == "lasso_button")
        #expect(ledger.selectionActionCount == 2)
        #expect(ledger.isSelectionActionPending)
        // The source is consumed by one request.
        ledger.recordSelectionActionRequested()
        #expect(ledger.lastSelectionActionSource == "timeline")
        ledger.recordSubtitleMoveMode(isActive: true)
        ledger.recordSubtitleMoveMode(isActive: false)
        #expect(ledger.subtitleMoveModeActivationCount == 1)
        ledger.recordTrackpadGesture("pan", route: "canonical_playhead")
        #expect(ledger.trackpadGestureCount == 1 && ledger.lastTrackpadGesture == "pan")
    }
}
