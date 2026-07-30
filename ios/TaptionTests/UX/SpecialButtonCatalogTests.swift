import Testing
@testable import Taption

struct SpecialButtonCatalogTests {
    @Test func catalogContainsExactlySixteenStableCases() {
        #expect(SpecialButtonCatalog.allCases.count == 16)
        // Raw values are the persisted identifiers; they must stay stable.
        #expect(
            SpecialButtonCatalog.allCases.map(\.rawValue) == [
                "skipBoundaries",
                "stepFrames",
                "playPause",
                "loopPlayback",
                "alignTiming",
                "cutSubtitle",
                "cutClip",
                "eraseSelection",
                "lassoSelection",
                "spellCorrection",
                "translateEnglish",
                "editMode",
                "saveProject",
                "microphone",
                "undo",
                "redo",
            ]
        )
    }

    @Test func rawValuesRoundTripThroughCodable() throws {
        for button in SpecialButtonCatalog.allCases {
            let data = try JSONEncoder().encode(button)
            let decoded = try JSONDecoder().decode(SpecialButtonCatalog.self, from: data)
            #expect(decoded == button)
        }
    }

    @Test func onlySkipAndStepAreDirectional() {
        let directional = SpecialButtonCatalog.allCases.filter { $0.activation == .directional }
        #expect(directional == [.skipBoundaries, .stepFrames])
        #expect(SpecialButtonCatalog.skipBoundaries.reverseSymbolName == "backward.fill")
        #expect(SpecialButtonCatalog.stepFrames.reverseSymbolName == "chevron.left")
        #expect(SpecialButtonCatalog.playPause.reverseSymbolName == nil)
    }

    @Test func cutButtonsCarrySubtitleAndClipTintRoles() {
        #expect(SpecialButtonCatalog.cutSubtitle.tintRole == .subtitleCut)
        #expect(SpecialButtonCatalog.cutClip.tintRole == .clipCut)
        #expect(SpecialButtonCatalog.playPause.tintRole == .neutral)
        let tinted = SpecialButtonCatalog.allCases.filter { $0.tintRole != .neutral }
        #expect(tinted == [.cutSubtitle, .cutClip])
    }

    @Test func everyButtonHasEitherASymbolOrAGlyph() {
        for button in SpecialButtonCatalog.allCases {
            let hasSymbol = button.primarySymbolName != nil
            let hasGlyph = button.textGlyph != nil
            #expect(hasSymbol != hasGlyph, "\(button.rawValue) must have exactly one of symbol/glyph")
        }
        #expect(SpecialButtonCatalog.alignTiming.textGlyph == "I")
        #expect(SpecialButtonCatalog.spellCorrection.textGlyph == "가")
        #expect(SpecialButtonCatalog.translateEnglish.textGlyph == "ABC")
    }

    @Test func accessibilityAndLocalizationIdentifiersAreSnakeCased() {
        #expect(SpecialButtonCatalog.skipBoundaries.accessibilityIdentifier == "button.special.skip_boundaries")
        #expect(SpecialButtonCatalog.cutSubtitle.accessibilityIdentifier == "button.special.cut_subtitle")
        #expect(SpecialButtonCatalog.playPause.localizationKey == "special_button.play_pause")
        // Identifiers are unique across the catalog.
        let ids = Set(SpecialButtonCatalog.allCases.map(\.accessibilityIdentifier))
        #expect(ids.count == SpecialButtonCatalog.allCases.count)
    }

    @Test func defaultPlacementsFitWithinSlotBudgetAndAreUnique() {
        #expect(SpecialButtonCatalog.placementSlotCount == 6)
        #expect(SpecialButtonCatalog.placementColumnCount * SpecialButtonCatalog.placementRowCount == SpecialButtonCatalog.placementSlotCount)
        #expect(SpecialButtonCatalog.defaultPlacements.count <= SpecialButtonCatalog.placementSlotCount)
        #expect(Set(SpecialButtonCatalog.defaultPlacements).count == SpecialButtonCatalog.defaultPlacements.count)
        #expect(SpecialButtonCatalog.defaultPlacements.contains(.lassoSelection))
    }

    @Test func suggestedKeyChordsMatchExpectedDefaults() {
        #expect(SpecialButtonCatalog.undo.suggestedKeyChord == SpecialButtonKeyChord(keyInput: "z", modifiers: [.command]))
        #expect(SpecialButtonCatalog.redo.suggestedKeyChord == SpecialButtonKeyChord(keyInput: "z", modifiers: [.command, .shift]))
        #expect(SpecialButtonCatalog.playPause.suggestedKeyChord == SpecialButtonKeyChord(keyInput: " ", modifiers: []))
        #expect(SpecialButtonCatalog.loopPlayback.suggestedKeyChord == nil)
    }
}
