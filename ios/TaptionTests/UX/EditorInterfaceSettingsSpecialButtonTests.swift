import Testing
@testable import Taption

@MainActor
struct EditorInterfaceSettingsSpecialButtonTests {
    @Test func defaultsUseCatalogDefaultPlacementsAndEmptyBindings() {
        let settings = EditorInterfaceSettings()
        #expect(settings.specialButtonPlacements == SpecialButtonCatalog.defaultPlacements)
        #expect(settings.specialButtonKeyBindings.isEmpty)
    }

    @Test func placementsAndBindingsRoundTripThroughCodable() throws {
        let settings = EditorInterfaceSettings(
            specialButtonPlacements: [.microphone, .undo, .redo],
            specialButtonKeyBindings: [
                SpecialButtonKeyBinding(action: .undo, chord: SpecialButtonKeyChord(keyInput: "z", modifiers: [.command])),
            ]
        )
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: data)

        #expect(decoded.specialButtonPlacements == [.microphone, .undo, .redo])
        #expect(decoded.specialButtonKeyBindings.count == 1)
        #expect(decoded.specialButtonKeyBindings.first?.action == .undo)
    }

    @Test func legacyPayloadWithoutSpecialButtonKeysDecodesToDefaults() throws {
        let legacyDecoded = try JSONDecoder().decode(
            EditorInterfaceSettings.self,
            from: try #require(#"{"textSizeStep":-2}"#.data(using: .utf8))
        )
        #expect(legacyDecoded.specialButtonPlacements == SpecialButtonCatalog.defaultPlacements)
        #expect(legacyDecoded.specialButtonKeyBindings.isEmpty)
    }

    @Test func placementsDeduplicateAndCapToSixSlots() {
        let overfilled = EditorInterfaceSettings(
            specialButtonPlacements: [
                .playPause, .playPause, // duplicate collapses
                .skipBoundaries, .stepFrames, .cutSubtitle, .cutClip, .undo, .redo, // 7 uniques after dedupe
            ]
        )
        #expect(overfilled.specialButtonPlacements.count == SpecialButtonCatalog.placementSlotCount)
        // First-appearance order is preserved; the duplicate playPause counts once.
        #expect(overfilled.specialButtonPlacements == [.playPause, .skipBoundaries, .stepFrames, .cutSubtitle, .cutClip, .undo])
    }

    @Test func updatingPlacementsNormalizesAndPersists() throws {
        let updated = EditorInterfaceSettings().updatingSpecialButtonPlacements([.microphone, .microphone, .saveProject])
        #expect(updated.specialButtonPlacements == [.microphone, .saveProject])

        let data = try JSONEncoder().encode(updated)
        let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: data)
        #expect(decoded.specialButtonPlacements == [.microphone, .saveProject])
    }

    @Test func assigningKeyBindingAddsReassignsAndClears() {
        let base = EditorInterfaceSettings()
        let cmdZ = SpecialButtonKeyChord(keyInput: "z", modifiers: [.command])
        let cmdU = SpecialButtonKeyChord(keyInput: "u", modifiers: [.command])

        let assigned = base.updatingSpecialButtonKeyBinding(.undo, chord: cmdZ)
        #expect(assigned.specialButtonKeyBindings.count == 1)
        #expect(assigned.specialButtonKeyBindings.first?.chord == cmdZ)

        // Reassigning the same action replaces its chord (still one binding).
        let reassigned = assigned.updatingSpecialButtonKeyBinding(.undo, chord: cmdU)
        #expect(reassigned.specialButtonKeyBindings.count == 1)
        #expect(reassigned.specialButtonKeyBindings.first?.chord == cmdU)

        // Clearing removes it.
        let cleared = reassigned.updatingSpecialButtonKeyBinding(.undo, chord: nil)
        #expect(cleared.specialButtonKeyBindings.isEmpty)
    }

    @Test func assigningAChordStealsItFromAnyPriorOwner() {
        let cmdZ = SpecialButtonKeyChord(keyInput: "z", modifiers: [.command])
        let settings = EditorInterfaceSettings()
            .updatingSpecialButtonKeyBinding(.undo, chord: cmdZ)
            .updatingSpecialButtonKeyBinding(.redo, chord: cmdZ)

        // Only redo keeps ⌘Z; undo's binding is dropped by normalization.
        #expect(SpecialButtonShortcutResolver.action(forKeyInput: "z", modifiers: [.command], in: settings.specialButtonKeyBindings) == .redo)
        #expect(settings.specialButtonKeyBindings.contains { $0.action == .undo } == false)
    }

    @Test func adoptingNewSettingsPreservesUnrelatedFields() throws {
        // Adding special-button fields must not disturb existing round-trips.
        let settings = EditorInterfaceSettings(
            textSizeStep: 2,
            playheadSliceAction: .subtitle,
            specialButtonPlacements: [.cutSubtitle]
        )
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: data)
        #expect(decoded.textSizeStep == 2)
        #expect(decoded.playheadSliceAction == .subtitle)
        #expect(decoded.specialButtonPlacements == [.cutSubtitle])
    }
}
