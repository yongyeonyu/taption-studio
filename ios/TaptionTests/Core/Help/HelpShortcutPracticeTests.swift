import Foundation
import Testing
@testable import Taption

/// Owner 2026-11-06: shortcuts read as the reader's own keyboard, a drawn keyboard lights
/// the asked keys, and the shortcut practice passes only on the asked shortcut.
struct HelpShortcutPracticeTests {
    @Test func windowsNamesTheModifiersAndAppleKeepsTheSymbols() {
        let splitClip = SpecialButtonKeyChord(keyInput: "b", modifiers: [.command])
        #expect(HelpKeyboardLayout.apple.keyLabels(for: splitClip) == ["⌘", "B"])
        #expect(HelpKeyboardLayout.windows.keyLabels(for: splitClip) == ["Win", "B"])
        let moveClip = SpecialButtonKeyChord(keyInput: "rightArrow", modifiers: [.option, .command])
        #expect(HelpKeyboardLayout.windows.keyLabels(for: moveClip) == ["Win", "Alt", "→"])
        #expect(HelpKeyboardLayout.windows.display("⌃+⌫") == "Ctrl+Backspace")
        #expect(HelpKeyboardLayout.windows.display("⌫ / ⌦") == "Backspace / Delete")
        #expect(HelpKeyboardLayout.apple.display("⌘+B") == "⌘+B")
    }

    @Test func everyShortcutStepHasAChordTheKeyboardCanLight() throws {
        for step in HelpTourCatalog.shortcutPractice {
            let actionID = try #require(step.shortcutActionID, "\(step.id)")
            let chord = try #require(HelpShortcutPractice.chord(for: actionID, overrides: []), "\(step.id)")
            for layout in HelpKeyboardLayout.allCases {
                let drawn = Set(HelpShortcutKeyboardLayout.rows(for: layout).flatMap { $0 }.map(\.keyID))
                let lit = HelpShortcutKeyboardLayout.litKeyIDs(for: chord)
                #expect(lit.isSubset(of: drawn), "\(step.id) \(layout) misses \(lit.subtracting(drawn))")
            }
            #expect(step.chapter.isShortcutChapter)
            #expect(step.anchors == .none)
        }
    }

    @Test func drawnKeysAreUniqueForSwiftUI() {
        for layout in HelpKeyboardLayout.allCases {
            let ids = HelpShortcutKeyboardLayout.rows(for: layout).flatMap { $0 }.map(\.id)
            #expect(Set(ids).count == ids.count, "\(layout)")
        }
    }

    @Test func theCardFollowsTheReadersRemapping() {
        let override = KeyboardShortcutCatalog.Override(
            actionID: "toggle_marker",
            chord: SpecialButtonKeyChord(keyInput: "k", modifiers: [.control])
        )
        #expect(HelpShortcutPractice.chord(for: "toggle_marker", overrides: [override])?.keyInput == "k")
        #expect(HelpShortcutPractice.chord(for: "toggle_marker", overrides: [])?.keyInput == "m")
        #expect(HelpShortcutPractice.chord(for: HelpShortcutPractice.undoActionID, overrides: [])?.keyInput == "z")
    }

    @Test func routesReportTheirRemappableAction() {
        #expect(HelpShortcutPractice.actionID(forRoute: "step_frame_right") == "step_frame_next")
        #expect(HelpShortcutPractice.actionID(forRoute: "move_down") == "move_subtitle_end")
        #expect(HelpShortcutPractice.actionID(forRoute: "undo_subtitle_edit") == HelpShortcutPractice.undoActionID)
        #expect(HelpShortcutPractice.actionID(for: .splitAtPlayhead) == "split_clip")
    }

    @Test func aShortcutStepPassesOnlyForItsShortcut() throws {
        let step = try #require(HelpTourCatalog.step("shortcutSplitClip"))
        let start = HelpPracticeObservation()
        var right = start
        right.shortcutCount = 1
        right.lastShortcutActionID = "split_clip"
        #expect(step.isComplete(from: start, to: right, lastGesture: nil))
        var wrong = start
        wrong.shortcutCount = 1
        wrong.lastShortcutActionID = "play_pause"
        #expect(!step.isComplete(from: start, to: wrong, lastGesture: nil))
        // A shortcut run before the step started does not count.
        #expect(!step.isComplete(from: right, to: right, lastGesture: nil))
    }

    @Test func theShortcutChapterNeverJoinsTheTouchWidgetChecklist() {
        let chapters = HelpTourProgressStore.chapters(steps: HelpTourCatalog.practice, completed: [])
        #expect(!chapters.contains { $0.chapter.isShortcutChapter })
        #expect(HelpTourCatalog.chapter(after: .shortcutEditing, in: HelpTourCatalog.practice) == nil)
    }

    /// Owner 2026-11-07: two chapters, playback and moving, then editing.
    @Test func theShortcutPracticeIsTwoChaptersThatHandOn() {
        let playback = HelpTourCatalog.shortcutPractice.filter { $0.chapter == .shortcutPlayback }.map(\.id)
        let editing = HelpTourCatalog.shortcutPractice.filter { $0.chapter == .shortcutEditing }.map(\.id)
        #expect(playback == ["shortcutPlay", "shortcutFrame", "shortcutSubtitleEnd"])
        #expect(editing == ["shortcutPushEnd", "shortcutSplitClip", "shortcutUndo", "shortcutMarker"])
        let steps = HelpTourCatalog.handOnSteps(after: .shortcutPlayback, hasHardwareKeyboard: false)
        #expect(HelpTourCatalog.chapter(after: .shortcutPlayback, in: steps) == .shortcutEditing)
        #expect(HelpTourCatalog.chapter(after: .shortcutEditing, in: steps) == nil)
    }

    /// The touch widget's last chapter offers the shortcuts only with a hardware keyboard.
    @Test func theTouchWidgetHandsOnToShortcutsOnlyWithAKeyboard() {
        let without = HelpTourCatalog.handOnSteps(after: .timeline, hasHardwareKeyboard: false)
        #expect(HelpTourCatalog.chapter(after: .timeline, in: without) == nil)
        let with = HelpTourCatalog.handOnSteps(after: .timeline, hasHardwareKeyboard: true)
        #expect(HelpTourCatalog.chapter(after: .timeline, in: with) == .shortcutPlayback)
    }

    /// Progress is saved like the touch widget's, and the touch widget's Start over keeps it.
    @Test func shortcutProgressIsSavedAndResumes() throws {
        let defaults = try #require(UserDefaults(suiteName: "HelpShortcutPracticeTests.progress"))
        defaults.removePersistentDomain(forName: "HelpShortcutPracticeTests.progress")
        #expect(HelpTourCatalog.shortcutResumeChapter(completed: []) == .shortcutPlayback)
        for id in ["shortcutPlay", "shortcutFrame", "shortcutSubtitleEnd", "scrub"] {
            HelpTourProgressStore.markCompleted(id, defaults: defaults)
        }
        let completed = HelpTourProgressStore.completedStepIDs(defaults: defaults)
        #expect(completed.isSuperset(of: ["shortcutPlay", "shortcutFrame", "shortcutSubtitleEnd"]))
        #expect(HelpTourCatalog.shortcutResumeChapter(completed: completed) == .shortcutEditing)
        #expect(KeyboardShortcutsHelpView.practiceProgressText(completed: completed) == "3/7")
        HelpTourProgressStore.reset(defaults: defaults)
        #expect(HelpTourProgressStore.completedStepIDs(defaults: defaults) == ["shortcutPlay", "shortcutFrame", "shortcutSubtitleEnd"])
        let all = Set(HelpTourCatalog.shortcutPractice.map(\.id))
        #expect(HelpTourCatalog.shortcutResumeChapter(completed: all) == .shortcutPlayback)
        defaults.removePersistentDomain(forName: "HelpShortcutPracticeTests.progress")
    }

    @Test func iPhoneOffersThePracticeOnlyWithAKeyboard() {
        #expect(KeyboardShortcutsHelpView.offersPractice(isPad: true, hasHardwareKeyboard: false))
        #expect(!KeyboardShortcutsHelpView.offersPractice(isPad: false, hasHardwareKeyboard: false))
        #expect(KeyboardShortcutsHelpView.offersPractice(isPad: false, hasHardwareKeyboard: true))
    }

    /// Owner 2026-11-07: the sample has two speakers with built-in avatars, so the face
    /// button finds a speaker with expressions and the expression step can pass.
    @Test func thePracticeSampleGivesTheFaceButtonASpeakerWithExpressions() throws {
        let rows = (0..<3).map { index in
            SubtitleSegment(index: index + 1, start: Double(index * 2), end: Double(index * 2 + 1), text: "Line \(index)")
        }
        let seeded = HelpPracticeSampleSpeakers.seeded(rows)
        let ids = HelpPracticeSampleSpeakers.speakerIDs.map(SpeakerPresentation.normalizedStoredSpeaker)
        #expect(seeded.map(\.speaker) == [ids[0], ids[1], ids[0]])
        #expect(ids[0] != ids[1])
        let style = HelpPracticeSampleSpeakers.seeded(SubtitleStyleSettings.desktopDefault)
        for segment in seeded {
            let target = try #require(TrackpadSpeakerAvatarTargetResolver.resolve(
                subtitles: seeded,
                selectedSubtitleID: segment.id,
                settings: style
            ))
            #expect(target.hasExpressions)
        }
        #expect(TrackpadSpeakerAvatarTargetResolver.resolve(
            subtitles: rows,
            selectedSubtitleID: rows[0].id,
            settings: SubtitleStyleSettings.desktopDefault
        ) == nil)
    }
}
