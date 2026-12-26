import Foundation
import Testing
@testable import TaptionThemeKit

/// UXD015H-A: WCAG 2.2 SC 1.4.3 / 1.4.11 guard for every shipped theme leaf.
struct EditorThemeContrastPolicyTests {
    private static func quantized(_ hex: String) throws -> EditorThemeColorMath.QuantizedColor {
        let rgb = try EditorThemeRGB(hex: hex)
        return .init(red: Int(rgb.red), green: Int(rgb.green), blue: Int(rgb.blue), alpha: 1_000)
    }

    @Test func countInkContrastsWithOpaqueFlagsAcrossTheLuminanceCrossover() throws {
        let flags = try ["#FFCC3D", "#006B33", "#52A6FF", "#EFDB78"].map(Self.quantized)
        let grays = (0...255).map {
            EditorThemeColorMath.QuantizedColor(red: $0, green: $0, blue: $0, alpha: 1_000)
        }
        for fill in flags + grays {
            let ink = EditorThemeSemanticColors.opaqueFillInk(on: fill)
            #expect(ink.isOpaque)
            #expect(EditorThemeColorMath.contrastRatio(of: ink, on: fill) >= EditorThemeContrastPolicy.textMinimum,
                    "\(ink.hexString) on \(fill.hexString)")
        }
    }

    @Test func everyBundledThemeClearsEveryLeafRequirement() {
        let catalog = EditorThemePaletteCatalog.bundled
        #expect(catalog.themes.count == 36)
        var measured = 0
        for theme in catalog.themes {
            let violations = EditorThemeContrastPolicy.violations(in: theme)
            #expect(violations.isEmpty, "\(theme.id): \(violations.map { "\($0.requirementID) \($0.ratio)<\($0.minimum)" })")
            measured += 1
        }
        #expect(measured == 36)
    }

    @Test func shippedCustomDefaultClearsEveryLeafRequirement() throws {
        let seed = try EditorThemeCustomPalette.factorySeed()
        #expect(try seed.contrastViolations().isEmpty)
        try seed.validateContrast()
    }

    @Test func correctionIsANoOpForEveryBundledTheme() {
        for theme in EditorThemePaletteCatalog.bundled.themes {
            #expect(EditorThemeContrastPolicy.correcting(theme).colors == theme.colors, "\(theme.id)")
        }
    }

    @Test func everyTextRoleUsesItsTokenSizeAndTheNormalTextBar() {
        for role in EditorThemeContrastTextRole.allCases {
            #expect(role.pointSize >= 10 && role.pointSize <= 18, "\(role)")
            #expect(role.minimumRatio == 4.5, "\(role) \(role.pointSize)pt \(role.weight)")
        }
        #expect(EditorThemeContrastPolicy.isLargeText(pointSize: 24, weight: .regular))
        #expect(EditorThemeContrastPolicy.isLargeText(pointSize: 19, weight: .bold))
        #expect(!EditorThemeContrastPolicy.isLargeText(pointSize: 18, weight: .semibold))
        #expect(EditorThemeContrastPolicy.textMinimum(pointSize: 24, weight: .regular) == 3)
    }

    @Test func requirementTableIsUniqueAndCoversTextAndGraphics() {
        let table = EditorThemeContrastPolicy.requirements
        #expect(Set(table.map(\.id)).count == table.count)
        #expect(table.contains { $0.kind == .text })
        #expect(table.contains { $0.kind == .nonText })
        #expect(table.allSatisfy { $0.kind == .text ? $0.minimumRatio == 4.5 : $0.minimumRatio == 3 })
        let required = EditorThemeColorID.requiredThemeIDs
        for requirement in table {
            let base = requirement.foreground.colorID
            #expect(required.contains(base) || required.contains("\(base).onDark"), "\(requirement.id)")
        }
    }

    // MARK: Negative control

    /// A deliberately low-contrast palette must be caught, then corrected
    /// without touching any surface and without moving the foreground hue.
    @Test func checkerCatchesAndCorrectsADeliberatelyLowContrastPalette() throws {
        let blue = EditorThemePaletteCatalog.bundled.theme(id: "blue")
        var colors = blue.colors
        colors[EditorThemeColorID.inkMuted] = "#2A2C32"
        colors["\(EditorThemeColorID.stateDestructive).onDark"] = "#5A2420"
        colors["\(EditorThemeColorID.timelineWaveform).onDark"] = "#24272E"
        let broken = try EditorThemePaletteDefinition(
            id: "broken", appearanceFamily: blue.appearanceFamily,
            splitArrangement: blue.splitArrangement, colors: colors
        )

        let violations = EditorThemeContrastPolicy.violations(in: broken)
        let failing = Set(violations.map(\.foregroundColorID))
        #expect(failing.contains(EditorThemeColorID.inkMuted))
        #expect(failing.contains("\(EditorThemeColorID.stateDestructive).onDark"))
        #expect(failing.contains("\(EditorThemeColorID.timelineWaveform).onDark"))
        #expect(violations.allSatisfy { $0.ratio < $0.minimum })

        let corrected = EditorThemeContrastPolicy.correcting(broken)
        #expect(EditorThemeContrastPolicy.violations(in: corrected).isEmpty)
        for id in EditorThemeColorID.requiredThemeIDs where id.hasPrefix("surface.") {
            #expect(corrected.colors[id] == broken.colors[id])
        }
        let before = EditorThemeOKLCH.lch(try Self.quantized(colors["\(EditorThemeColorID.stateDestructive).onDark"]!))
        let after = EditorThemeOKLCH.lch(try Self.quantized(corrected.colors["\(EditorThemeColorID.stateDestructive).onDark"]!))
        #expect(EditorThemeColorMath.hueDistanceDegrees(before.hue, after.hue) < 3)
        #expect(after.lightness > before.lightness)
    }

    @Test func correctionMovesANearMissByTheSmallestStep() throws {
        let panel = try Self.quantized("#24272E") // blue surface.elevated
        let nearMiss = try Self.quantized("#E2644F")
        #expect(EditorThemeColorMath.contrastRatio(of: nearMiss, on: panel) < 4.5)
        let corrected = EditorThemeOKLCH.correctLightness(of: nearMiss, satisfying: [(panel, 1_000, 4.5)])
        #expect(EditorThemeColorMath.contrastRatio(of: corrected, on: panel) >= 4.5)
        #expect(EditorThemeColorMath.channelDistance(corrected, nearMiss) <= 8)
    }

    // MARK: Custom palette path

    @Test func customPaletteContrastIsFlaggedAndClampedButNeverPersisted() throws {
        let seed = try EditorThemeCustomPalette.factorySeed()
        var colors = seed.colors
        let accent = "\(EditorThemeColorID.accentA).onDark"
        colors[accent] = "#1A1F2E" // the user picks an accent that matches the dark panel
        colors[EditorThemeColorID.inkSecondary] = "#30384A"
        let custom = try EditorThemeCustomPalette(
            baseThemeID: seed.baseThemeID,
            appearanceFamily: seed.appearanceFamily,
            splitArrangement: seed.splitArrangement,
            colors: colors
        )

        let violations = try custom.contrastViolations()
        #expect(violations.contains { $0.foregroundColorID == accent })
        #expect(violations.contains { $0.foregroundColorID == EditorThemeColorID.inkSecondary })
        #expect(throws: EditorThemeCustomPaletteError.self) { try custom.validateContrast() }
        do {
            try custom.validateContrast()
        } catch let EditorThemeCustomPaletteError.contrastBelowMinimum(requirement, colorID, ratio, minimum) {
            #expect(!requirement.isEmpty)
            #expect(colorID == violations.first?.foregroundColorID)
            #expect(ratio < minimum)
        }

        // Validation of the payload itself is unchanged: saved palettes load.
        try custom.validate(in: .bundled)
        let raw = try custom.resolvedDefinition()
        #expect(raw.colors[accent] == "#1A1F2E")
        #expect(custom.colors[accent] == "#1A1F2E")

        let safe = try custom.contrastSafeResolvedDefinition()
        #expect(EditorThemeContrastPolicy.violations(in: safe).isEmpty)
        #expect(safe.colors[accent] != "#1A1F2E")
        #expect(safe.colors[EditorThemeColorID.surfacePanel] == raw.colors[EditorThemeColorID.surfacePanel])
        let catalogSafe = try EditorThemePaletteCatalog.bundled.contrastSafeResolvedPaletteDefinition(for: custom)
        #expect(catalogSafe.colors == safe.colors)
    }

    @Test func splitCustomPaletteChecksTheLowerControlSurface() throws {
        let base = EditorThemePaletteCatalog.bundled.theme(id: "aurora-contrast")
        var colors = base.colors
        let jump = "\(EditorThemeColorID.timelineJumpInk).onDark"
        colors[jump] = base.colors[EditorThemeColorID.surfaceTouchWidget]
        let custom = try EditorThemeCustomPalette(
            baseThemeID: base.id,
            appearanceFamily: base.appearanceFamily,
            splitArrangement: base.splitArrangement,
            colors: colors
        )
        #expect(try custom.contrastViolations().contains { $0.foregroundColorID == jump })
        #expect(EditorThemeContrastPolicy.violations(in: try custom.contrastSafeResolvedDefinition()).isEmpty)
    }

    @Test func minimumOpacityKeepsTheAuthoredWashWhenItAlreadyPasses() throws {
        let white = EditorThemeColorMath.QuantizedColor(red: 255, green: 255, blue: 255, alpha: 1_000)
        let darkSurface = try Self.quantized("#101225")
        let midBlue = try Self.quantized("#145F87")
        #expect(EditorThemeContrastPolicy.minimumOpacity(
            of: white, over: darkSurface, minimumRatio: 3, authoredOpacity: 0.48) == 0.48)
        let raised = EditorThemeContrastPolicy.minimumOpacity(
            of: white, over: midBlue, minimumRatio: 4.5, authoredOpacity: 0.42)
        #expect(raised > 0.42)
        let ink = EditorThemeColorMath.QuantizedColor(
            red: 255, green: 255, blue: 255, alpha: Int((raised * 1_000).rounded()))
        #expect(EditorThemeColorMath.contrastRatio(of: ink, on: midBlue) >= 4.5)
        let lower = EditorThemeColorMath.QuantizedColor(
            red: 255, green: 255, blue: 255, alpha: Int(((raised - 0.01) * 1_000).rounded()))
        #expect(EditorThemeColorMath.contrastRatio(of: lower, on: midBlue)
            < 4.5 + EditorThemeContrastPolicy.correctionMargin)
    }
}
