import Foundation
import Testing
@testable import TaptionThemeKit

struct EditorThemeCustomPaletteTests {
    @Test func factorySeedUsesBundledCustomDefaultAndAll116Leaves() throws {
        let catalog = EditorThemePaletteCatalog.bundled
        let seed = try EditorThemeCustomPalette.factorySeed(in: catalog)
        let customDefault = try #require(catalog.customThemeDefault)

        #expect(seed == customDefault)
        #expect(seed.baseThemeID == "blue")
        #expect(seed.appearanceFamily == "dark")
        #expect(seed.splitArrangement == nil)
        #expect(seed.colors[EditorThemeColorID.surfaceApp] == "#0E1118")
        #expect(seed.colors[EditorThemeColorID.accentSignature + ".onDark"] == "#2656FF")
        #expect(seed.colors[EditorThemeColorID.accentA + ".onDark"] == "#9479FF")
        #expect(seed.colors[EditorThemeColorID.accentB + ".onDark"] == "#00D4FF")
        #expect(seed.colors[EditorThemeColorID.stateDestructive + ".onDark"] == "#FF4D9E")
        #expect(seed.colors.count == 116)
        #expect(Set(seed.colors.keys) == EditorThemeColorID.requiredThemeIDs)
        let background = try #require(seed.colors[EditorThemeColorID.surfaceToolbar])
        let backgroundRGB = try EditorThemeRGB(hex: background)
        let backgroundColor = EditorThemeColorMath.QuantizedColor(
            red: Int(backgroundRGB.red), green: Int(backgroundRGB.green),
            blue: Int(backgroundRGB.blue), alpha: 1_000
        )
        for id in [
            EditorThemeColorID.stateQueueFilenameCompleted,
            EditorThemeColorID.stateQueueFilenameFailed,
            EditorThemeColorID.stateQueueFilenameNoSpeech
        ] {
            let hex = try #require(seed.colors["\(id).onDark"])
            let rgb = try EditorThemeRGB(hex: hex)
            let ink = EditorThemeColorMath.QuantizedColor(
                red: Int(rgb.red), green: Int(rgb.green),
                blue: Int(rgb.blue), alpha: 1_000
            )
            #expect(EditorThemeColorMath.contrastRatio(of: ink, on: backgroundColor) >= 4.5)
        }
        let groupHex = try #require(seed.colors[EditorThemeColorID.stateProjectGroupIcon + ".onDark"])
        let groupRGB = try EditorThemeRGB(hex: groupHex)
        let groupInk = EditorThemeColorMath.QuantizedColor(
            red: Int(groupRGB.red), green: Int(groupRGB.green),
            blue: Int(groupRGB.blue), alpha: 1_000
        )
        let cardHex = try #require(seed.colors[EditorThemeColorID.surfaceElevated])
        let cardRGB = try EditorThemeRGB(hex: cardHex)
        let card = EditorThemeColorMath.QuantizedColor(
            red: Int(cardRGB.red), green: Int(cardRGB.green),
            blue: Int(cardRGB.blue), alpha: 1_000
        )
        #expect(EditorThemeColorMath.contrastRatio(of: groupInk, on: card) >= 4.5)
    }

    @Test func payloadRoundTripCanonicalizesHexWithoutChangingRGB() throws {
        let seed = try EditorThemeCustomPalette.factorySeed()
        var colors = seed.colors
        let leaf = EditorThemeColorID.accentSignature + ".onDark"
        colors[leaf] = "#c9a227"

        let custom = try EditorThemeCustomPalette(
            baseThemeID: seed.baseThemeID,
            appearanceFamily: seed.appearanceFamily,
            splitArrangement: seed.splitArrangement,
            colors: colors
        )
        let decoded = try JSONDecoder().decode(
            EditorThemeCustomPalette.self,
            from: JSONEncoder().encode(custom)
        )

        #expect(decoded == custom)
        #expect(decoded.colors[leaf] == "#C9A227")
        #expect(decoded.overrides == decoded.colors)
    }

    @Test func decoderAcceptsLegacyOverridesKeyButEncodesCanonicalColorsKey() throws {
        let seed = try EditorThemeCustomPalette.factorySeed()
        var object = try #require(
            JSONSerialization.jsonObject(
                with: JSONEncoder().encode(seed),
                options: [.mutableContainers]
            ) as? [String: Any]
        )
        object["overrides"] = object.removeValue(forKey: "colors")

        let decoded = try JSONDecoder().decode(
            EditorThemeCustomPalette.self,
            from: JSONSerialization.data(withJSONObject: object)
        )
        let encoded = try #require(
            JSONSerialization.jsonObject(
                with: JSONEncoder().encode(decoded),
                options: []
            ) as? [String: Any]
        )

        #expect(decoded == seed)
        #expect(encoded["colors"] != nil)
        #expect(encoded["overrides"] == nil)
    }

    @Test func validationRejectsMissingExtraAndInvalidLeaves() throws {
        let seed = try EditorThemeCustomPalette.factorySeed()

        var missing = seed.colors
        missing.removeValue(forKey: EditorThemeColorID.accentSignature + ".onDark")
        #expect(throws: EditorThemeCustomPaletteError.self) {
            try EditorThemeCustomPalette(
                baseThemeID: seed.baseThemeID,
                appearanceFamily: seed.appearanceFamily,
                colors: missing
            )
        }

        var extra = seed.colors
        extra["future.unknown"] = "#010203"
        #expect(throws: EditorThemeCustomPaletteError.self) {
            try EditorThemeCustomPalette(
                baseThemeID: seed.baseThemeID,
                appearanceFamily: seed.appearanceFamily,
                colors: extra
            )
        }

        var invalidHex = seed.colors
        invalidHex[EditorThemeColorID.accentSignature + ".onDark"] = "#12"
        #expect(throws: EditorThemeCustomPaletteError.self) {
            try EditorThemeCustomPalette(
                baseThemeID: seed.baseThemeID,
                appearanceFamily: seed.appearanceFamily,
                colors: invalidHex
            )
        }
    }

    @Test func validationRejectsInvalidAppearanceTopology() throws {
        let seed = try EditorThemeCustomPalette.factorySeed()

        #expect(throws: EditorThemeCustomPaletteError.self) {
            try EditorThemeCustomPalette(
                baseThemeID: seed.baseThemeID,
                appearanceFamily: "sepia",
                colors: seed.colors
            )
        }
        #expect(throws: EditorThemeCustomPaletteError.self) {
            try EditorThemeCustomPalette(
                baseThemeID: seed.baseThemeID,
                appearanceFamily: "dark",
                splitArrangement: "lightUpperDarkLower",
                colors: seed.colors
            )
        }
        #expect(throws: EditorThemeCustomPaletteError.self) {
            try EditorThemeCustomPalette(
                baseThemeID: seed.baseThemeID,
                appearanceFamily: "split",
                colors: seed.colors
            )
        }
    }

    @Test func signatureIsStableForDictionaryOrderAndChangesForOneLeaf() throws {
        let seed = try EditorThemeCustomPalette.factorySeed()
        let reordered = try EditorThemeCustomPalette(
            baseThemeID: seed.baseThemeID,
            appearanceFamily: seed.appearanceFamily,
            splitArrangement: seed.splitArrangement,
            colors: Dictionary(uniqueKeysWithValues: seed.colors.sorted {
                $0.key > $1.key
            })
        )
        #expect(reordered.signature == seed.signature)

        var changedColors = seed.colors
        changedColors[EditorThemeColorID.timelineWaveform + ".onDark"] = "#123456"
        let changed = try EditorThemeCustomPalette(
            baseThemeID: seed.baseThemeID,
            appearanceFamily: seed.appearanceFamily,
            splitArrangement: seed.splitArrangement,
            colors: changedColors
        )
        #expect(changed.signature != seed.signature)
    }

    @Test func resolutionUsesCustomLeavesAndPreservesBuiltInCatalog() throws {
        let bundled = EditorThemePaletteCatalog.bundled
        let blue = bundled.theme(id: "blue")
        let seed = try EditorThemeCustomPalette.factorySeed(in: bundled)
        var colors = seed.colors
        colors[EditorThemeColorID.accentA + ".onDark"] = "#010203"
        let custom = try EditorThemeCustomPalette(
            baseThemeID: seed.baseThemeID,
            appearanceFamily: seed.appearanceFamily,
            splitArrangement: seed.splitArrangement,
            colors: colors
        )

        let resolved = try bundled.resolvedPaletteDefinition(
            for: custom,
            id: "custom-preview"
        )
        #expect(resolved.id == "custom-preview")
        #expect(resolved.colors[EditorThemeColorID.accentA + ".onDark"] == "#010203")
        #expect(resolved.colors.count == 116)

        let withCustom = try bundled.addingCustomPalette(custom)
        let expectedAccent = try EditorThemeRGB(hex: "#010203")
        #expect(withCustom.themes.count == bundled.themes.count + 1)
        #expect(withCustom.itemRGB(
            themeID: "custom",
            colorID: EditorThemeColorID.accentA,
            onLightSurface: false
        ) == expectedAccent)
        #expect(bundled.themes.count == 36)
        #expect(bundled.theme(id: "blue").colors == blue.colors)
    }

    @Test func resolutionFillsAForwardCatalogLeafFromTheSavedBaseOnly() throws {
        let bundled = EditorThemePaletteCatalog.bundled
        let seed = try EditorThemeCustomPalette.factorySeed(in: bundled)
        var futureBaseColors = seed.colors
        futureBaseColors["timeline.futureRole.onDark"] = "#A1B2C3"
        let futureBase = try EditorThemePaletteDefinition(
            id: "blue",
            appearanceFamily: seed.appearanceFamily,
            splitArrangement: seed.splitArrangement,
            colors: futureBaseColors
        )
        let futureCatalog = EditorThemePaletteCatalog(
            schemaVersion: bundled.schemaVersion,
            colorGroupOrder: bundled.colorGroupOrder,
            roleBindings: bundled.roleBindings,
            stateRules: bundled.stateRules,
            themes: [futureBase]
        )

        let resolved = try seed.resolvedDefinition(in: futureCatalog)
        #expect(resolved.colors["timeline.futureRole.onDark"] == "#A1B2C3")
        #expect(resolved.colors[EditorThemeColorID.accentA + ".onDark"] ==
            seed.colors[EditorThemeColorID.accentA + ".onDark"])
    }

    @Test func olderSavedPaletteFillsOnlyNewColorLeavesOnEditing() throws {
        let catalog = EditorThemePaletteCatalog.bundled
        let seed = try EditorThemeCustomPalette.factorySeed(in: catalog)
        var savedColors = seed.colors
        let authoredID = EditorThemeColorID.accentA + ".onDark"
        savedColors[authoredID] = "#123456"
        for id in EditorThemeColorID.backwardCompatibleAddedIDs {
            savedColors.removeValue(forKey: id)
        }

        let oldPayload = try EditorThemeCustomPalette(
            baseThemeID: seed.baseThemeID,
            appearanceFamily: seed.appearanceFamily,
            splitArrangement: seed.splitArrangement,
            colors: savedColors
        )
        let reloaded = try JSONDecoder().decode(
            EditorThemeCustomPalette.self,
            from: JSONEncoder().encode(oldPayload)
        )
        let resolved = try reloaded.resolvedDefinition(in: catalog)
        let editable = try reloaded.completingMissingColors(in: catalog)
        let base = catalog.theme(id: seed.baseThemeID)

        #expect(reloaded.colors.count == 108)
        #expect(reloaded.colors[authoredID] == "#123456")
        #expect(resolved.colors[authoredID] == "#123456")
        #expect(editable.colors.count == 116)
        #expect(editable.colors[authoredID] == "#123456")
        for id in EditorThemeColorID.backwardCompatibleAddedIDs {
            #expect(reloaded.colors[id] == nil)
            #expect(resolved.colors[id] == base.colors[id])
            #expect(editable.colors[id] == base.colors[id])
        }
    }

    @Test func recentSavedPaletteKeepsQueueColorsWhenAddingGroupIcon() throws {
        let catalog = EditorThemePaletteCatalog.bundled
        let seed = try EditorThemeCustomPalette.factorySeed(in: catalog)
        var colors = seed.colors
        for id in EditorThemeColorID.backwardCompatibleProjectGroupIconIDs {
            colors.removeValue(forKey: id)
        }
        let saved = try EditorThemeCustomPalette(
            baseThemeID: seed.baseThemeID,
            appearanceFamily: seed.appearanceFamily,
            colors: colors
        )
        let editable = try saved.completingMissingColors(in: catalog)
        #expect(saved.colors.count == 114)
        #expect(editable.colors.count == 116)
        for id in EditorThemeColorID.backwardCompatibleQueueFilenameIDs {
            #expect(editable.colors[id] == seed.colors[id])
        }
        for id in EditorThemeColorID.backwardCompatibleProjectGroupIconIDs {
            #expect(editable.colors[id] == catalog.theme(id: seed.baseThemeID).colors[id])
        }
    }
}
