import Testing
@testable import Taption

struct SpecialButtonKeyBindingTests {
    @Test func keyChordFoldsLetterCaseButPreservesSpecialInputs() {
        #expect(SpecialButtonKeyChord(keyInput: "Z", modifiers: [.command]).keyInput == "z")
        #expect(SpecialButtonKeyChord(keyInput: "z", modifiers: [.command]) == SpecialButtonKeyChord(keyInput: "Z", modifiers: [.command]))
        // Space, backspace and digits are preserved verbatim.
        #expect(SpecialButtonKeyChord(keyInput: " ", modifiers: []).keyInput == " ")
        #expect(SpecialButtonKeyChord(keyInput: "\u{8}", modifiers: []).keyInput == "\u{8}")
        #expect(SpecialButtonKeyChord(keyInput: "5", modifiers: []).keyInput == "5")
    }

    @Test func keyChordEqualityIsModifierSetSensitive() {
        let cmdZ = SpecialButtonKeyChord(keyInput: "z", modifiers: [.command])
        let cmdShiftZ = SpecialButtonKeyChord(keyInput: "z", modifiers: [.command, .shift])
        #expect(cmdZ != cmdShiftZ)
        // Modifier set is order-independent.
        #expect(
            SpecialButtonKeyChord(keyInput: "z", modifiers: [.shift, .command])
                == SpecialButtonKeyChord(keyInput: "z", modifiers: [.command, .shift])
        )
    }

    @Test func keyChordDisplayStringSortsModifiersAndNamesSpecialKeys() {
        #expect(SpecialButtonKeyChord(keyInput: "z", modifiers: [.shift, .command]).displayString == "⌘⇧Z")
        #expect(SpecialButtonKeyChord(keyInput: " ", modifiers: []).displayString == "Space")
        #expect(SpecialButtonKeyChord(keyInput: "\u{8}", modifiers: [.command]).displayString == "⌘⌫")
    }

    @Test func keyChordRoundTripsThroughCodableWithSortedModifiers() throws {
        let chord = SpecialButtonKeyChord(keyInput: "b", modifiers: [.control, .command, .shift])
        let data = try JSONEncoder().encode(chord)
        let decoded = try JSONDecoder().decode(SpecialButtonKeyChord.self, from: data)
        #expect(decoded == chord)
        // Modifiers persist as a sorted array for a stable on-disk form.
        let json = try #require(String(data: data, encoding: .utf8))
        #expect(json.contains("\"command\""))
    }

    @Test func bindingRoundTripsThroughCodable() throws {
        let binding = SpecialButtonKeyBinding(
            action: .cutClip,
            chord: SpecialButtonKeyChord(keyInput: "b", modifiers: [.command, .shift])
        )
        let data = try JSONEncoder().encode(binding)
        let decoded = try JSONDecoder().decode(SpecialButtonKeyBinding.self, from: data)
        #expect(decoded == binding)
    }

    @Test func resolverMatchesBoundChordAndIgnoresUnbound() {
        let bindings = [
            SpecialButtonKeyBinding(action: .undo, chord: SpecialButtonKeyChord(keyInput: "z", modifiers: [.command])),
            SpecialButtonKeyBinding(action: .redo, chord: SpecialButtonKeyChord(keyInput: "z", modifiers: [.command, .shift])),
        ]
        #expect(SpecialButtonShortcutResolver.action(forKeyInput: "z", modifiers: [.command], in: bindings) == .undo)
        #expect(SpecialButtonShortcutResolver.action(forKeyInput: "Z", modifiers: [.command, .shift], in: bindings) == .redo)
        // Unbound chord and empty input resolve to nil.
        #expect(SpecialButtonShortcutResolver.action(forKeyInput: "q", modifiers: [.command], in: bindings) == nil)
        #expect(SpecialButtonShortcutResolver.action(forKeyInput: "", modifiers: [.command], in: bindings) == nil)
    }

    @Test func resolverEmptyBindingsLeavesEverythingUnresolved() {
        #expect(SpecialButtonShortcutResolver.action(forKeyInput: "z", modifiers: [.command], in: []) == nil)
    }

    @Test func normalizeKeepsOneBindingPerActionAndPerChordFavoringLastWrite() {
        let bindings = [
            SpecialButtonKeyBinding(action: .undo, chord: SpecialButtonKeyChord(keyInput: "z", modifiers: [.command])),
            // Reassign the SAME action to a new chord — last write wins.
            SpecialButtonKeyBinding(action: .undo, chord: SpecialButtonKeyChord(keyInput: "u", modifiers: [.command])),
            // A DIFFERENT action claims the ⌘Z chord — the original chord owner is dropped.
            SpecialButtonKeyBinding(action: .redo, chord: SpecialButtonKeyChord(keyInput: "z", modifiers: [.command])),
        ]
        let normalized = SpecialButtonShortcutResolver.normalized(bindings)

        #expect(normalized.count == 2)
        // undo now owns ⌘U; redo owns ⌘Z.
        #expect(SpecialButtonShortcutResolver.action(forKeyInput: "u", modifiers: [.command], in: normalized) == .undo)
        #expect(SpecialButtonShortcutResolver.action(forKeyInput: "z", modifiers: [.command], in: normalized) == .redo)
    }

    @Test func normalizeDropsEmptyChords() {
        let bindings = [
            SpecialButtonKeyBinding(action: .undo, chord: SpecialButtonKeyChord(keyInput: "", modifiers: [.command])),
            SpecialButtonKeyBinding(action: .redo, chord: SpecialButtonKeyChord(keyInput: "z", modifiers: [.command])),
        ]
        let normalized = SpecialButtonShortcutResolver.normalized(bindings)
        #expect(normalized.map(\.action) == [.redo])
    }

    // MARK: - Q7 responder gating

    private var sampleBindings: [SpecialButtonKeyBinding] {
        [
            SpecialButtonKeyBinding(action: .undo, chord: SpecialButtonKeyChord(keyInput: "z", modifiers: [.command])),
            SpecialButtonKeyBinding(action: .playPause, chord: SpecialButtonKeyChord(keyInput: " ", modifiers: [])),
        ]
    }

    @Test func gatedActionFiresModifiedChordEvenWhileEditing() {
        #expect(
            SpecialButtonShortcutResolver.gatedAction(
                forKeyInput: "z", modifiers: [.command], in: sampleBindings,
                isEditingText: true, isSubtitleSplitPopupPresented: false
            ) == .undo
        )
    }

    @Test func gatedActionSuppressesUnmodifiedChordWhileEditing() {
        // Bare Space must not hijack typing while editing text...
        #expect(
            SpecialButtonShortcutResolver.gatedAction(
                forKeyInput: " ", modifiers: [], in: sampleBindings,
                isEditingText: true, isSubtitleSplitPopupPresented: false
            ) == nil
        )
        // ...but fires when not editing.
        #expect(
            SpecialButtonShortcutResolver.gatedAction(
                forKeyInput: " ", modifiers: [], in: sampleBindings,
                isEditingText: false, isSubtitleSplitPopupPresented: false
            ) == .playPause
        )
    }

    @Test func gatedActionIsSuppressedDuringSubtitleSplitPopup() {
        #expect(
            SpecialButtonShortcutResolver.gatedAction(
                forKeyInput: "z", modifiers: [.command], in: sampleBindings,
                isEditingText: false, isSubtitleSplitPopupPresented: true
            ) == nil
        )
    }
}
