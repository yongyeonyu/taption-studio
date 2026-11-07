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

    /// Owner 2026-11-07: every row ends flush on the right, with the function row and the
    /// inverted-T arrows, on both keyboards.
    @Test func everyKeyboardRowIsTheSameWidth() {
        for layout in HelpKeyboardLayout.allCases {
            let rows = HelpShortcutKeyboardLayout.rows(for: layout)
            #expect(rows.count == 6, "\(layout)")
            for (index, row) in rows.enumerated() {
                #expect(HelpShortcutKeyboardLayout.units(of: row) == HelpShortcutKeyboardLayout.rowUnits, "\(layout) row \(index)")
            }
            let ids = Set(rows.flatMap { $0 }.map(\.keyID))
            #expect(ids.isSuperset(of: ["escape", "f2", "\\", "'", "return", "tab", "upArrow", "downArrow"]))
        }
    }

    @Test func fixedKeysReadOnTheChosenKeyboard() {
        let redo = HelpShortcutPractice.chord(for: HelpShortcutPractice.redoActionID, overrides: [])
        #expect(redo.map(HelpKeyboardLayout.windows.keyLabels(for:)) == ["Win", "Shift", "Z"])
        let slice = HelpShortcutPractice.chord(for: "slice_subtitle", overrides: [])
        #expect(slice.map(HelpKeyboardLayout.apple.keyLabels(for:)) == ["⇧"])
        #expect(HelpShortcutKeyboardLayout.litKeyIDs(for: slice) == ["mod.shift"])
        let commit = HelpShortcutPractice.chord(for: HelpShortcutPractice.commitTextActionID, overrides: [])
        #expect(commit.map(HelpKeyboardLayout.windows.keyLabels(for:)) == ["Enter"])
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

    /// Owner 2026-11-07: every shortcut in Help's list, in six chapters that hand on in order.
    @Test func theShortcutPracticeCoversEveryShortcutInSixChapters() {
        let ids = HelpTourCatalog.shortcutPractice.compactMap(\.shortcutActionID)
        #expect(Set(ids).count == ids.count, "each step asks for its own shortcut")
        #expect(ids.count == HelpTourCatalog.shortcutPractice.count)
        let remappable = Set(KeyboardShortcutCatalog.remappableActions.map(\.id))
        #expect(remappable.isSubset(of: Set(ids)), "missing \(remappable.subtracting(ids))")
        for fixed in [HelpShortcutPractice.undoActionID, HelpShortcutPractice.redoActionID,
                      HelpShortcutPractice.snapBoundaryActionID, HelpShortcutPractice.editTextActionID,
                      HelpShortcutPractice.softBreakActionID, HelpShortcutPractice.selectTextActionID] {
            #expect(ids.contains(fixed), "\(fixed)")
        }
        let steps = HelpTourCatalog.handOnSteps(after: .shortcutPlayback, hasHardwareKeyboard: false)
        var chapter = HelpTourChapter.shortcutPlayback
        var order = [chapter]
        while let next = HelpTourCatalog.chapter(after: chapter, in: steps) {
            order.append(next)
            chapter = next
        }
        #expect(order == HelpTourChapter.shortcutChapters)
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
        let playback = HelpTourCatalog.shortcutPractice.filter { $0.chapter == .shortcutPlayback }.map(\.id)
        for id in playback + ["scrub"] {
            HelpTourProgressStore.markCompleted(id, defaults: defaults)
        }
        let completed = HelpTourProgressStore.completedStepIDs(defaults: defaults)
        #expect(completed.isSuperset(of: Set(playback)))
        #expect(HelpTourCatalog.shortcutResumeChapter(completed: completed) == .shortcutEditing)
        #expect(KeyboardShortcutsHelpView.practiceProgressText(completed: completed)
            == "\(playback.count)/\(HelpTourCatalog.shortcutPractice.count)")
        HelpTourProgressStore.reset(defaults: defaults)
        #expect(HelpTourProgressStore.completedStepIDs(defaults: defaults) == Set(playback))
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

    /// Owner 2026-11-07: a practice the app never finishes cannot leave the factory tool
    /// targets in place; the saved settings come back on the next launch.
    @MainActor @Test func anUnfinishedPracticeKeepsTheReadersSettingsForRecovery() throws {
        let name = "HelpShortcutPracticeTests.recovery"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        #expect(HelpPracticeSettingsRecovery.pending(defaults: defaults) == nil)
        let own = EditorInterfaceSettings()
            .updatingPlayheadSliceAction(.subtitle)
            .updatingPlayheadEraserTarget(.subtitle)
        HelpPracticeSettingsRecovery.save(own, defaults: defaults)
        let pending = try #require(HelpPracticeSettingsRecovery.pending(defaults: defaults))
        #expect(pending.playheadSliceAction == .subtitle)
        #expect(pending.playheadEraserTarget == .subtitle)
        HelpPracticeSettingsRecovery.clear(defaults: defaults)
        #expect(HelpPracticeSettingsRecovery.pending(defaults: defaults) == nil)
        defaults.removePersistentDomain(forName: name)
    }
}
