import Foundation
import SwiftUI
import TaptionThemeKit
import UIKit

private extension EditorThemeColorMath.QuantizedColor {
    init(swiftUIColor color: Color) {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        self.init(
            red: EditorThemeColorMath.quantize(Double(red), scale: 255),
            green: EditorThemeColorMath.quantize(Double(green), scale: 255),
            blue: EditorThemeColorMath.quantize(Double(blue), scale: 255),
            alpha: EditorThemeColorMath.quantize(Double(alpha), scale: 1_000)
        )
    }

    var swiftUIColor: Color {
        Color(
            red: Double(red) / 255,
            green: Double(green) / 255,
            blue: Double(blue) / 255,
            opacity: Double(alpha) / 1_000
        )
    }
}

/// Mode-aware surface ramp for one editor theme.
///
/// The layers are semantic rather than opacity-based: base canvas, content
/// panel, raised popup, recessed work area, toolbar, top rail, light scroll
/// surface and touch-widget surface. Dark, light and split appearances can
/// therefore change elevation without inverting one another or leaking a
/// hard-coded neutral from a different theme.
fileprivate struct EditorThemeSurfaceDesign {
    let app: Color
    let panel: Color
    let elevated: Color
    let recessed: Color
    let toolbar: Color
    let topRail: Color
    let scroll: Color
    let touchWidget: Color
    let primaryInk: Color
    let secondaryInk: Color
    let mutedInk: Color

    init(theme: EditorThemePaletteDefinition) {
        app = theme.color(EditorThemeColorID.surfaceApp)
        panel = theme.color(EditorThemeColorID.surfacePanel)
        elevated = theme.color(EditorThemeColorID.surfaceElevated)
        recessed = theme.color(EditorThemeColorID.surfaceRecessed)
        toolbar = theme.color(EditorThemeColorID.surfaceToolbar)
        topRail = theme.color(EditorThemeColorID.surfaceTopRail)
        scroll = theme.color(EditorThemeColorID.surfaceScroll)
        touchWidget = theme.color(EditorThemeColorID.surfaceTouchWidget)
        primaryInk = theme.color(EditorThemeColorID.inkPrimary)
        secondaryInk = theme.color(EditorThemeColorID.inkSecondary)
        mutedInk = theme.color(EditorThemeColorID.inkMuted)
    }
}

/// User-selectable semantic color palettes for the editor chrome.
///
/// The first four raw values are retained for settings written by older builds.
/// Every palette owns a complete functional family instead of a single tint:
/// primary/secondary accents, timeline handles, waveform, warnings and surfaces.
enum EditorAccentTheme: String, Codable, Sendable {
    case custom
    case blue
    case orange
    case green
    case yellow
    case violetNoir = "violet-noir"
    case arcticBlue = "arctic-blue"
    case rosePaper = "rose-paper"
    case sageStudio = "sage-studio"
    case warmSand = "warm-sand"
    case lavenderFog = "lavender-fog"
    case auroraContrast = "aurora-contrast"
    case fluorescentSplit = "fluorescent-split"
    case neonSplit = "neon-split"
    case monoContrast = "mono-contrast"
    case cobaltSplit = "cobalt-split"
    case watercolorSplit = "watercolor-split"
    // Owner (666 follow-up): eye-strain palettes. Every surface, ink and
    // accent in these two is drawn from the warm half of the wheel
    // (0-90 degrees), so the blue channel is always the smallest of the three
    // and never exceeds 90% of red. See `LowBlueChromeContract`.
    case amberShieldLight = "amber-shield-light"
    case amberShieldDark = "amber-shield-dark"
    case blueprintDark = "blueprint-dark"
    case electricLimeDark = "electric-lime-dark"
    case neonPulseDark = "neon-pulse-dark"
    case pastelMonoLight = "pastel-mono-light"
    case hanjiWarmLight = "hanji-warm-light"
    case forestCanopyLight = "forest-canopy-light"
    case moonlitSeaSplit = "moonlit-sea-split"
    case pastelSkySplit = "pastel-sky-split"
    case desertSunSplit = "desert-sun-split"
    case velvetSignalDark = "velvet-signal-dark"
    case copperNocturneDark = "copper-nocturne-dark"
    case evergreenCinemaDark = "evergreen-cinema-dark"
    case porcelainArcadeLight = "porcelain-arcade-light"
    case mintLedgerLight = "mint-ledger-light"
    case apricotGalleryLight = "apricot-gallery-light"
    case midnightMosaicSplit = "midnight-mosaic-split"
    case eclipseGardenSplit = "eclipse-garden-split"
    case graphiteLagoonSplit = "graphite-lagoon-split"

    /// Built-in catalog order only. The custom sentinel is rendered as its own
    /// leading settings row and never participates in bundled-palette audits.
    nonisolated static let allCases: [Self] = [
        .blue, .orange, .green, .yellow, .violetNoir,
        .arcticBlue, .rosePaper, .sageStudio, .warmSand, .lavenderFog,
        .auroraContrast, .fluorescentSplit, .neonSplit, .monoContrast,
        .cobaltSplit, .watercolorSplit, .amberShieldLight, .amberShieldDark,
        .blueprintDark, .electricLimeDark, .neonPulseDark,
        .pastelMonoLight, .hanjiWarmLight, .forestCanopyLight,
        .moonlitSeaSplit, .pastelSkySplit, .desertSunSplit,
        .velvetSignalDark, .copperNocturneDark, .evergreenCinemaDark,
        .porcelainArcadeLight, .mintLedgerLight, .apricotGalleryLight,
        .midnightMosaicSplit, .eclipseGardenSplit, .graphiteLagoonSplit
    ]

    // Theme-slot references are visual starting points, not persisted names.
    // Public labels are authored product names in the localization catalog.
    // Persisted ids and existing palette values remain stable.

    enum AppearanceFamily: String, Sendable {
        case dark
        case light
        case split
    }

    enum SplitArrangement: String, Sendable {
        case lightUpperDarkLower
        case darkUpperLightLower
    }

    /// Presentation family shown on the settings swatch. Split palettes keep
    /// the editor light while drawing the touch and direct-control islands dark.
    nonisolated var appearanceFamily: AppearanceFamily {
        switch self {
        case .custom:
            let snapshot = EditorAccentThemeRuntime.currentSnapshot
            return AppearanceFamily(
                rawValue: snapshot.theme == .custom
                    ? snapshot.customPalette?.appearanceFamily ?? "dark"
                    : "dark"
            ) ?? .dark
        case .blue, .orange, .green, .yellow, .violetNoir, .blueprintDark,
             .electricLimeDark, .neonPulseDark, .velvetSignalDark,
             .copperNocturneDark, .evergreenCinemaDark:
            return .dark
        case .arcticBlue, .rosePaper, .sageStudio, .warmSand, .lavenderFog,
             .pastelMonoLight, .hanjiWarmLight, .forestCanopyLight,
             .porcelainArcadeLight, .mintLedgerLight, .apricotGalleryLight:
            return .light
        case .auroraContrast, .fluorescentSplit, .neonSplit,
             .monoContrast, .cobaltSplit, .watercolorSplit, .moonlitSeaSplit,
             .pastelSkySplit, .desertSunSplit, .midnightMosaicSplit,
             .eclipseGardenSplit, .graphiteLagoonSplit:
            return .split
        case .amberShieldLight:
            return .light
        case .amberShieldDark:
            return .dark
        }
    }

    nonisolated var splitArrangement: SplitArrangement? {
        switch self {
        case .custom:
            let snapshot = EditorAccentThemeRuntime.currentSnapshot
            guard snapshot.theme == .custom,
                  let rawValue = snapshot.customPalette?.splitArrangement else {
                return nil
            }
            return SplitArrangement(rawValue: rawValue)
        case .auroraContrast, .fluorescentSplit, .neonSplit,
             .moonlitSeaSplit, .pastelSkySplit, .desertSunSplit:
            return .lightUpperDarkLower
        case .monoContrast, .cobaltSplit, .watercolorSplit:
            return .darkUpperLightLower
        case .midnightMosaicSplit, .eclipseGardenSplit, .graphiteLagoonSplit:
            return .darkUpperLightLower
        default:
            return nil
        }
    }

    /// Split palettes deliberately support both polarities. The upper editor
    /// surface owns this value; the lower direct-control surface is the inverse.
    nonisolated var prefersLightAppearance: Bool {
        switch splitArrangement {
        case .lightUpperDarkLower:
            return true
        case .darkUpperLightLower:
            return false
        case nil:
            return appearanceFamily == .light
        }
    }

    nonisolated static let builtInThemes = Self.allCases

    nonisolated static let darkThemes = builtInThemes.filter { $0.appearanceFamily == .dark }

    nonisolated static let lightThemes = builtInThemes.filter { $0.appearanceFamily == .light }

    nonisolated static let splitThemes = builtInThemes.filter { $0.appearanceFamily == .split }

    /// Owner ("화이트 테마에서 화이트 색상을 퓨어 화이트 말고 웜 화이트로, 화이트
    /// 모드 별로 단계별 적용"): all six light-mode choices stay in their
    /// persisted/menu order and form ONE warm-white ramp across that order.
    /// Rank 1 is the near-neutral paper white (never `#FFFFFF`); each step
    /// lowers the blue channel and raises the red-minus-blue warmth of every
    /// surface slot, so rank 6 is the fully warm low-blue paper.
    ///
    /// Do not infer this from raw values: settings persistence relies on those
    /// identifiers staying put, and the ramp is menu order, not enum spelling.
    /// `nil` means the palette is not a light-mode surface at all.
    var warmWhiteSurfaceRank: Int? {
        switch self {
        case .arcticBlue:
            return 1
        case .rosePaper:
            return 2
        case .sageStudio:
            return 3
        case .warmSand:
            return 4
        case .lavenderFog:
            return 5
        case .amberShieldLight:
            return 6
        default:
            return nil
        }
    }

    var usesDarkTouchWidgetAppearance: Bool {
        splitArrangement == .lightUpperDarkLower
    }

    /// Complete palette definition loaded from the one bundled JSON source.
    private var catalogDefinition: EditorThemePaletteDefinition {
        let snapshot = EditorAccentThemeRuntime.currentSnapshot
        if self == .custom, snapshot.theme == .custom,
           let definition = snapshot.customDefinition {
            return definition
        }
        return EditorThemePaletteCatalog.bundled.theme(
            id: self == .custom ? EditorAccentTheme.blue.rawValue : rawValue
        )
    }

    /// Surface hierarchy tuned as one family. Every HEX value comes from the
    /// catalog, so a later palette adjustment edits data rather than Swift.
    fileprivate var surfaceDesign: EditorThemeSurfaceDesign {
        EditorThemeSurfaceDesign(theme: catalogDefinition)
    }

    private var resolvesUpperRolesOnLight: Bool {
        prefersLightAppearance
    }

    private func roleColor(
        _ roleID: String,
        onLightSurface: Bool? = nil
    ) -> Color {
        guard let colorID = EditorThemePaletteCatalog.bundled.roleBindings[roleID] else {
            // A missing bundled binding is a programming error, but it is not
            // worth taking the editor down for during a render pass.
            assertionFailure("Theme catalog is missing role \(roleID)")
            return .primary
        }
        return catalogDefinition.pairedColor(
            colorID,
            onLightSurface: onLightSurface ?? resolvesUpperRolesOnLight
        )
    }

    private func itemColor(
        _ colorID: String,
        onLightSurface: Bool? = nil
    ) -> Color {
        catalogDefinition.pairedColor(
            colorID,
            onLightSurface: onLightSurface ?? resolvesUpperRolesOnLight
        )
    }

    private func stateColor(_ colorID: String) -> Color {
        catalogDefinition.color(
            "\(colorID).\(resolvesUpperRolesOnLight ? "onLight" : "onDark")"
        )
    }

    /// Signature is retained for the picker swatch only. Functional screen
    /// positions use the shared A/B role table below.
    var signatureAccent: Color {
        catalogDefinition.pairedColor(
            EditorThemeColorID.accentSignature,
            onLightSurface: resolvesUpperRolesOnLight
        )
    }

    var accentA: Color {
        roleColor(EditorThemeRoleID.selection)
    }

    var accentB: Color {
        catalogDefinition.pairedColor(
            EditorThemeColorID.accentB,
            onLightSurface: resolvesUpperRolesOnLight
        )
    }

    var waveformEmphasis: Color {
        itemColor(EditorThemeColorID.timelineWaveform)
    }

    /// Migration-safe legacy name: all primary selection chrome is A.
    var darkAccent: Color { accentA }

    /// Selected clip, cut arrows and editor emphasis are A in every theme.
    var clipEmphasis: Color {
        roleColor(EditorThemeRoleID.timelineEmphasis)
    }

    /// Cut tint belongs to the B support family.
    var subtitleCutTint: Color {
        roleColor(EditorThemeRoleID.secondaryAction)
    }

    /// Supporting silence chrome keeps the original B family; the waveform
    /// receives its own stronger light/dark pair below.
    var silenceLane: Color {
        roleColor(EditorThemeRoleID.secondaryAction)
    }

    var infoAccent: Color {
        roleColor(EditorThemeRoleID.information)
    }

    var menuSelectionAccent: Color {
        roleColor(EditorThemeRoleID.selection)
    }

    var destructiveAccent: Color {
        stateColor(EditorThemeColorID.stateDestructive)
    }

    var alertAccent: Color {
        stateColor(EditorThemeColorID.stateAlert)
    }

    var warningAccent: Color {
        stateColor(EditorThemeColorID.stateWarning)
    }

    var clipPlayheadAccent: Color { clipEmphasis }

    var timingEditAccent: Color {
        roleColor(EditorThemeRoleID.timelineEdit)
    }

    var playheadRestingAccent: Color {
        itemColor(EditorThemeColorID.playheadTail)
    }

    /// One role in one location across all palettes: no theme-specific
    /// selection override may unexpectedly change the marked controls.
    var subtitleSegmentHighlightOverride: Color? { nil }

    /// Three-token preview used by the settings swatch.
    var previewColors: [Color] {
        if appearanceFamily == .split {
            return [surfaceDesign.panel, surfaceDesign.touchWidget, signatureAccent]
        }
        return [surfaceDesign.app, surfaceDesign.panel, signatureAccent]
    }

    var playheadMovingAccent: Color {
        itemColor(EditorThemeColorID.playheadTail)
    }
}
/// Speaker-slot colors as they render in editor **chrome** — the subtitle-row
/// speaker badge, the badge picker, the speaker lane.
///
/// `SpeakerSlot.colorHex` is persisted identity, not a chrome color: it is
/// written into SRT through `SRTSpeakerColorCodec` and it seeds the user's
/// subtitle style. It must never change. White mode therefore keeps each
/// slot's hue family and only lowers its lightness, so the four slots stay
/// mutually distinguishable while the badge glyph clears the 4.5:1 text bar on
/// the light panel (which also carries the 1pt badge stroke past 3:1).
///
/// A literal complement (hue rotation) would have made every slot readable too,
/// but it would have destroyed the thing the color is for: S1 must stay "the
/// blue speaker" in both appearances. Darkening inside the family keeps that.
nonisolated enum SpeakerSlotChromePalette {
    /// Stored slot hex (uppercase, no `#`) -> white-mode chrome hex.
    nonisolated static let whiteModeHexByStoredHex: [String: String] = [
        "579DFF": "1D4ED8", // Speaker 1 · blue    2.38:1 -> 4.89:1
        "75C76B": "166534", // Speaker 2 · green   1.80:1 -> 5.20:1
        "FF9F2F": "92400E", // Speaker 3 · orange  1.78:1 -> 5.17:1
        "D682FF": "7E22CE"  // Speaker 4 · violet  2.15:1 -> 5.09:1
    ]

    nonisolated static func normalizedKey(_ rawHex: String) -> String {
        var raw = rawHex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if raw.hasPrefix("#") {
            raw.removeFirst()
        }
        return raw
    }

    /// Dark mode returns the stored color untouched.
    nonisolated static func chromeHex(for storedHex: String, isWhiteModeEnabled: Bool) -> String {
        guard isWhiteModeEnabled,
              let mapped = whiteModeHexByStoredHex[normalizedKey(storedHex)] else {
            return storedHex
        }
        return "#" + mapped
    }

    /// Fill/stroke base for a line with no speaker assigned (the dashed `--`
    /// badge). Dark mode keeps the legacy white wash.
    nonisolated static func unassignedChrome(isWhiteModeEnabled: Bool) -> Color {
        isWhiteModeEnabled ? Color.black.opacity(0.62) : Color.white.opacity(0.46)
    }

    /// The `--` glyph itself, held to the text bar.
    nonisolated static func unassignedGlyph(isWhiteModeEnabled: Bool) -> Color {
        isWhiteModeEnabled ? Color.black.opacity(0.74) : Color.white.opacity(0.58)
    }

    /// An imported speaker that maps onto no slot.
    nonisolated static func unmappedSpeakerChrome(isWhiteModeEnabled: Bool) -> Color {
        isWhiteModeEnabled ? Color.black.opacity(0.80) : Color.white.opacity(0.72)
    }
}

/// Owner (666 follow-up, eye strain): "지정해서 블루가 제일 적게 혹은 안 들어가게".
///
/// The rule this repo enforces, so "warm" is a number and not a feeling:
/// for every surface, ink and accent of a low-blue theme except the playhead
/// complement (the later owner contract requires an exact RGB inverse),
///   1. the blue channel is **strictly the smallest** of the three, and
///   2. `B <= 0.90 * R`.
///
/// (2) is deliberately relative rather than an absolute channel gap: a warm
/// near-black (#2A2622) and a warm near-white (#F8EEDC) cannot both satisfy a
/// fixed absolute distance, but both satisfy the ratio. `0.90` is the loosest
/// value that still forces a visible warm cast on a near-white surface, where
/// all three channels are compressed near 255 — roughly a 2700-3000K paper
/// white — while leaving the saturated accents (B/R around 0.1) far inside it.
///
/// Cost, stated rather than hidden: dropping the cool half of the wheel leaves
/// only 0-90 degrees of hue for eleven functional families, so a low-blue
/// palette cannot keep every family 25 degrees apart. Families that collide in
/// hue are separated by lightness instead (destructive #B91C18 vs the
/// menu-selection maroon #7A1F12 are 1.5 and 7.5 degrees apart but 5.6:1 vs
/// 9.0:1 on the panel). This is already how the shipped `orange` theme
/// behaves, where silence/destructive/alert are one single #F7768E.
///
/// Speaker slots are NOT part of this contract: `SpeakerSlotChromePalette` is
/// theme-independent (it maps persisted SRT identity, not chrome), so the four
/// slots keep their existing >= 25 degree separation in every theme including
/// these two.
nonisolated enum LowBlueChromeContract {
    static let maximumBlueOverRedRatio =
        EditorThemeColorMath.maximumLowBlueOverRedRatio

    static let themes: [EditorAccentTheme] = [.amberShieldLight, .amberShieldDark]

    /// True when `color` satisfies both clauses above.
    nonisolated static func satisfies(red: Double, green: Double, blue: Double) -> Bool {
        EditorThemeColorMath.satisfiesLowBlueContract(
            red: red,
            green: green,
            blue: blue,
            maximumBlueOverRedRatio: maximumBlueOverRedRatio
        )
    }
}

/// Process-wide mirror of the active accent theme for static tint contexts
/// (NLEClipStripVisualStyle, ScissorsTintPolicy) that cannot read the SwiftUI
/// environment. The palette contains a dictionary, so the active theme and its
/// custom payload are published and copied under one lock.
nonisolated enum EditorAccentThemeRuntime {
    struct Snapshot: Sendable {
        let theme: EditorAccentTheme
        let customPalette: EditorThemeCustomPalette?
        let customDefinition: EditorThemePaletteDefinition?

        init(
            theme: EditorAccentTheme,
            customPalette: EditorThemeCustomPalette?,
            customDefinition: EditorThemePaletteDefinition? = nil
        ) {
            self.theme = theme
            self.customPalette = customPalette
            self.customDefinition = customDefinition
        }

        var prefersLightAppearance: Bool {
            guard theme == .custom, let customPalette else {
                return theme.prefersLightAppearance
            }
            switch customPalette.splitArrangement {
            case EditorAccentTheme.SplitArrangement.lightUpperDarkLower.rawValue:
                return true
            case EditorAccentTheme.SplitArrangement.darkUpperLightLower.rawValue:
                return false
            default:
                return customPalette.appearanceFamily
                    == EditorAccentTheme.AppearanceFamily.light.rawValue
            }
        }
    }

    private final class Storage: @unchecked Sendable {
        private let lock = NSLock()
        private var theme: EditorAccentTheme = .blue
        private var customPalette: EditorThemeCustomPalette?
        private var customDefinition: EditorThemePaletteDefinition?

        func snapshot() -> Snapshot {
            lock.lock()
            defer { lock.unlock() }
            return Snapshot(
                theme: theme,
                customPalette: customPalette,
                customDefinition: customDefinition
            )
        }

        func update(
            theme: EditorAccentTheme,
            customPalette: EditorThemeCustomPalette?
        ) {
            // UXD015H-A: render the contrast-clamped copy; the persisted
            // payload (and the settings draft's warning) keep the raw colors.
            let resolvedDefinition = theme == .custom
                ? customPalette.flatMap { try? $0.contrastSafeResolvedDefinition() }
                : nil
            lock.lock()
            self.theme = theme
            self.customPalette = customPalette
            self.customDefinition = resolvedDefinition
            lock.unlock()
        }
    }

    private static let storage = Storage()

    static var currentTheme: EditorAccentTheme {
        storage.snapshot().theme
    }

    static var currentCustomPalette: EditorThemeCustomPalette? {
        storage.snapshot().customPalette
    }

    static var currentSnapshot: Snapshot {
        storage.snapshot()
    }

    static func update(
        theme: EditorAccentTheme,
        customPalette: EditorThemeCustomPalette?
    ) {
        storage.update(theme: theme, customPalette: customPalette)
    }
}

nonisolated final class EditorCustomThemeDefinitionCache: @unchecked Sendable {
    static let shared = EditorCustomThemeDefinitionCache()

    private let lock = NSLock()
    private var cachedPalette: EditorThemeCustomPalette?
    private var cachedBaseDefinition: EditorThemePaletteDefinition?
    private var cachedDefinition: EditorThemePaletteDefinition?
    private var storedResolutionCount = 0

    var resolutionCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return storedResolutionCount
    }

    func resolve(
        _ palette: EditorThemeCustomPalette,
        in catalog: EditorThemePaletteCatalog
    ) throws -> EditorThemePaletteDefinition {
        guard let baseDefinition = catalog.themes.first(where: {
            $0.id == palette.baseThemeID
        }) else {
            return try catalog.contrastSafeResolvedPaletteDefinition(for: palette)
        }
        lock.lock()
        defer { lock.unlock() }
        if cachedPalette == palette,
           cachedBaseDefinition == baseDefinition,
           let cachedDefinition {
            return cachedDefinition
        }
        let definition = try catalog.contrastSafeResolvedPaletteDefinition(for: palette)
        cachedPalette = palette
        cachedBaseDefinition = baseDefinition
        cachedDefinition = definition
        storedResolutionCount += 1
        return definition
    }
}

/// Q5 = A (2026-10-24): `Equatable` so a row that only *displays* chrome can be
/// a value-diffed `View` instead of being re-evaluated with its parent.
///
/// Equality is exact for rendering, and deliberately not "compare everything":
///
/// - The four inputs the color accessors actually read are compared —
///   `isWhiteModeEnabled`, `accentTheme`, the resolved `themeDefinition` and the
///   catalog's `roleBindings`. The bindings are included because a role is
///   resolved to a color ID *through the catalog* (`roleColor`), so the same
///   definition under a different binding table paints different colors.
/// - The rest of `EditorThemePaletteCatalog` is NOT compared. It carries all 36
///   bundled themes — roughly 4,700 hex strings — and walking that on every row
///   diff would cost more than the body re-evaluation this conformance exists to
///   avoid. Two catalogs that differ only in themes the palette does not resolve
///   cannot change a single pixel of this palette.
///
/// One pre-existing hazard is stated rather than hidden: `accentTheme == .custom`
/// reads `EditorAccentThemeRuntime.currentSnapshot` for `splitArrangement` and
/// `appearanceFamily`, i.e. process-wide state that is not captured here. A
/// palette built from `runtimeMirror` therefore has to be rebuilt when the
/// runtime changes; this conformance neither causes nor fixes that.
struct EditorChromePalette: Equatable {
    let isWhiteModeEnabled: Bool
    var accentTheme: EditorAccentTheme = .blue
    private let themeCatalog: EditorThemePaletteCatalog
    private let themeDefinition: EditorThemePaletteDefinition
    /// Only the untouched seed follows the new defaults. A personal palette
    /// keeps its independently authored transport, selection and action roles.
    let hasPersonalColors: Bool

    static func == (lhs: EditorChromePalette, rhs: EditorChromePalette) -> Bool {
        lhs.isWhiteModeEnabled == rhs.isWhiteModeEnabled
            && lhs.accentTheme == rhs.accentTheme
            && lhs.hasPersonalColors == rhs.hasPersonalColors
            && lhs.themeDefinition == rhs.themeDefinition
            && lhs.themeCatalog.roleBindings == rhs.themeCatalog.roleBindings
    }

    init(
        isWhiteModeEnabled: Bool,
        accentTheme: EditorAccentTheme = .blue,
        customTheme: EditorThemeCustomPalette? = nil,
        themeCatalog: EditorThemePaletteCatalog = .bundled,
        customThemeDefinitionCache: EditorCustomThemeDefinitionCache = .shared
    ) {
        self.isWhiteModeEnabled = isWhiteModeEnabled
        self.accentTheme = accentTheme
        self.hasPersonalColors = accentTheme == .custom && customTheme != nil
            && customTheme != themeCatalog.customThemeDefault
        if accentTheme == .custom,
           let customTheme,
           let customDefinition = try? customThemeDefinitionCache.resolve(
               customTheme,
               in: themeCatalog
           ) {
            self.themeCatalog = themeCatalog
            self.themeDefinition = customDefinition
        } else {
            self.themeCatalog = themeCatalog
            self.themeDefinition = themeCatalog.theme(
                id: accentTheme == .custom ? EditorAccentTheme.blue.rawValue : accentTheme.rawValue
            )
        }
    }

    /// Palette resolved from `EditorAccentThemeRuntime` for the few contexts
    /// that structurally cannot read the SwiftUI environment — `ButtonStyle`
    /// is not a `View`, so `@Environment` is never populated inside
    /// `makeBody`. `whiteModeEnabled == accentTheme.prefersLightAppearance`
    /// (see `EditorInterfaceSettings`), so the mirror is sufficient.
    static var runtimeMirror: EditorChromePalette {
        let snapshot = EditorAccentThemeRuntime.currentSnapshot
        return EditorChromePalette(
            isWhiteModeEnabled: snapshot.prefersLightAppearance,
            accentTheme: snapshot.theme,
            customTheme: snapshot.customPalette
        )
    }

    private var surfaceDesign: EditorThemeSurfaceDesign {
        EditorThemeSurfaceDesign(theme: themeDefinition)
    }

    private func itemColor(
        _ colorID: String,
        onLightSurface: Bool
    ) -> Color {
        themeDefinition.pairedColor(
            colorID,
            onLightSurface: onLightSurface
        )
    }

    private func roleColor(
        _ roleID: String,
        onLightSurface: Bool
    ) -> Color {
        // A user theme saved under an older schema can be missing a role that
        // newer code asks for. Fall back to the bundled catalog before giving
        // up, so an older theme degrades instead of taking the editor down.
        guard let colorID = themeCatalog.roleBindings[roleID]
            ?? EditorThemePaletteCatalog.bundled.roleBindings[roleID] else {
            assertionFailure("Theme catalog is missing role \(roleID)")
            return .primary
        }
        return themeDefinition.pairedColor(
            colorID,
            onLightSurface: onLightSurface
        )
    }

    private func stateColor(
        _ colorID: String,
        onLightSurface: Bool
    ) -> Color {
        themeDefinition.color(
            "\(colorID).\(onLightSurface ? "onLight" : "onDark")"
        )
    }

    /// Active dark-mode accent hue (drives primary/selection chrome + derived fills).
    private var darkAccent: Color {
        roleColor(
            EditorThemeRoleID.selection,
            onLightSurface: isWhiteModeEnabled
        )
    }

    var appBackground: Color { surfaceDesign.app }

    /// One continuous top rail across the subtitle and video panels.
    var topMenuBarBackground: Color { surfaceDesign.topRail }

    var panelBackground: Color { surfaceDesign.panel }

    /// Recessed working wells (global mini-map, trackpad touch surface) sit a
    /// step darker than the app base so they read as carved-in, never black.
    var surfaceRecessed: Color { surfaceDesign.recessed }

    /// Split themes follow the lower touch surface: dark-lower canvases are a
    /// slightly brighter dark gray, while light-lower canvases are a slightly
    /// darker light gray. Solid themes retain their recessed surface.
    var globalCanvasBackground: Color {
        themeDefinition.color(EditorThemeColorID.globalCanvasBackground)
    }

    /// Floating control strips (transport pill, zoom toolbar, keyboard edit
    /// bar) sit between panel and popup so the chrome keeps tonal variety.
    var toolbarBackground: Color { surfaceDesign.toolbar }

    var panelBackgroundAlt: Color {
        isWhiteModeEnabled ? surfaceDesign.app : surfaceDesign.toolbar
    }

    var border: Color {
        if accentTheme == .pastelMonoLight { return Color(white: 0.40) }
        return isWhiteModeEnabled
            ? Color(red: 0.400, green: 0.439, blue: 0.502) // #667080
            : Color.white.opacity(0.48)
    }

    var divider: Color {
        if accentTheme == .pastelMonoLight { return Color(white: 0.66) }
        return isWhiteModeEnabled
            ? Color(red: 0.620, green: 0.655, blue: 0.722) // #9EA7B8
            : Color.white.opacity(0.14)
    }

    var primaryText: Color {
        surfaceDesign.primaryInk
    }

    /// Exclusive subtitle-reorder body chrome. The pair stays inside the
    /// resolved theme's neutral surface/ink ramp and follows the upper editor
    /// appearance for split and custom palettes.
    var subtitleMoveFill: Color {
        isWhiteModeEnabled ? primaryText : surfaceRecessed
    }

    var subtitleMoveText: Color {
        isWhiteModeEnabled ? appBackground : primaryText
    }

    var secondaryText: Color {
        surfaceDesign.secondaryInk
    }

    var mutedText: Color {
        surfaceDesign.mutedInk
    }

    /// Placeholder / hint text. Still the faintest text step, but now above the
    /// 4.5:1 text bar instead of 2.7:1.
    var faintText: Color {
        surfaceDesign.mutedInk
    }

    var overlayScrim: Color {
        Color.black.opacity(TaptionDesignMetrics.modalScrimOpacity)
    }

    var popupBackground: Color { surfaceDesign.elevated }

    /// Hairline for popup command rows, secondary popup buttons and the
    /// playhead bubble. FEAT-001 (`THMPOL1104`): this used to be the primary
    /// accent, so every row of a menu wore the same gold outline as the one
    /// primary button and the selected state. It is now the theme's own ink
    /// at a wash, so warm palettes keep warm hairlines;
    /// the accent stays reserved for selection, the primary action and
    /// `accentPrimaryBorder` call sites that mean emphasis. Call sites keep
    /// multiplying it (0.65 enabled / 0.28 disabled), so the authored wash is
    /// the full-strength hairline, not the rendered one.
    var popupBorder: Color {
        primaryText.opacity(isWhiteModeEnabled ? 0.66 : 0.34)
    }

    /// Floating chrome always uses the theme's raised surface.
    var floatingPopupSurface: Color { popupBackground }

    /// Legacy call sites may still provide their old dark literal; the semantic
    /// raised surface intentionally replaces it in every appearance.
    func floatingPopupSurface(replacingDark _: Color) -> Color { popupBackground }

    var accentPrimary: Color {
        darkAccent
    }

    var accentSecondary: Color {
        roleColor(
            EditorThemeRoleID.secondaryAction,
            onLightSurface: isWhiteModeEnabled
        )
    }

    var globalCanvasSubtitleAccent: Color {
        themeDefinition.pairedColor(
            EditorThemeColorID.globalCanvasSubtitleSegment,
            onLightSurface: globalCanvasUsesLightAppearance
        )
    }

    var globalCanvasClipAccent: Color {
        themeDefinition.pairedColor(
            EditorThemeColorID.globalCanvasClipSegment,
            onLightSurface: globalCanvasUsesLightAppearance
        )
    }

    var globalCanvasSilenceAccent: Color {
        themeDefinition.pairedColor(
            EditorThemeColorID.globalCanvasSilenceSegment,
            onLightSurface: globalCanvasUsesLightAppearance
        )
    }

    var globalCanvasUsesLightAppearance: Bool {
        themeDefinition.rgb(EditorThemeColorID.globalCanvasBackground)
            .relativeLuminance >= 0.5
    }

    /// The overview viewport and playhead must remain visible independently of
    /// the user's signature accent. Several palettes intentionally use an
    /// accent close to the recessed canvas, so these two navigation truths use
    /// polarity-derived contrast instead.
    var globalCanvasViewportAccent: Color {
        EditorThemeSemanticColors.globalCanvasViewportAccent(
            usesLightAppearance: globalCanvasUsesLightAppearance
        ).swiftUIColor
    }

    var globalCanvasPlayheadAccent: Color {
        EditorThemeSemanticColors.globalCanvasPlayheadAccent(
            usesLightAppearance: globalCanvasUsesLightAppearance
        ).swiftUIColor
    }

    var accentWarning: Color {
        stateColor(
            EditorThemeColorID.stateWarning,
            onLightSurface: isWhiteModeEnabled
        )
    }

    var recognizedVoiceInputTextAccent: Color {
        infoAccentColor
    }

    /// JAM1125A01: caption text of a line with the jamo typing effect.
    var typingEffectTextAccent: Color {
        stateColor(
            EditorThemeColorID.stateSuccess,
            onLightSurface: isWhiteModeEnabled
        )
    }

    /// Theme-following info hue for chrome badges (zoom readout etc.).
    var infoAccentColor: Color {
        roleColor(
            EditorThemeRoleID.information,
            onLightSurface: isWhiteModeEnabled
        )
    }

    /// Theme-following old-yellow family for env-capable call sites.
    var clipEmphasisAccent: Color {
        roleColor(
            EditorThemeRoleID.timelineEmphasis,
            onLightSurface: isWhiteModeEnabled
        )
    }

    var accentAlert: Color {
        stateColor(
            EditorThemeColorID.stateAlert,
            onLightSurface: isWhiteModeEnabled
        )
    }

    var destructiveAccent: Color {
        stateColor(
            EditorThemeColorID.stateDestructive,
            onLightSurface: isWhiteModeEnabled
        )
    }

    var menuSelectionAccent: Color {
        roleColor(
            EditorThemeRoleID.selection,
            onLightSurface: isWhiteModeEnabled
        )
    }

    /// Bottom-menu icons are monochrome template artwork. These semantic
    /// leaves keep every state theme-aware without embedding colors in SF
    /// Symbols or custom vector glyphs.
    ///
    /// `THM8I4C2Q7`: split themes paint the menu on the lower control surface,
    /// so their icon roles must resolve against that surface too. Solid-theme
    /// values intentionally retain their existing upper/lower-identical path.
    var bottomMenuIconDefault: Color {
        if usesWarmChrome { return secondaryText }
        return hasSplitControlAppearance
            ? controlIslandPrimaryText.opacity(0.72)
            : chromeInk(0.72)
    }

    var bottomMenuIconSelected: Color {
        hasSplitControlAppearance ? controlAccentA : menuSelectionAccent
    }

    var bottomMenuIconDisabled: Color {
        hasSplitControlAppearance ? controlIslandMutedText : mutedText
    }

    var bottomMenuIconProgress: Color {
        guard hasSplitControlAppearance else { return infoAccentColor }
        return roleColor(
            EditorThemeRoleID.information,
            onLightSurface: usesLightControlAppearance
        )
    }

    var bottomMenuIconError: Color {
        guard hasSplitControlAppearance else { return destructiveAccent }
        return stateColor(
            EditorThemeColorID.stateDestructive,
            onLightSurface: usesLightControlAppearance
        )
    }

    var timingEditAccent: Color {
        roleColor(
            EditorThemeRoleID.timelineEdit,
            onLightSurface: isWhiteModeEnabled
        )
    }

    var playheadRestingAccent: Color {
        itemColor(
            EditorThemeColorID.playheadTail,
            onLightSurface: isWhiteModeEnabled
        )
    }

    var playheadMovingAccent: Color {
        itemColor(
            EditorThemeColorID.playheadTail,
            onLightSurface: isWhiteModeEnabled
        )
    }

    var playheadTailAccent: Color {
        itemColor(
            EditorThemeColorID.playheadTail,
            onLightSurface: isWhiteModeEnabled
        )
    }

    var playheadFrontKnobAccent: Color {
        itemColor(
            EditorThemeColorID.playheadFrontKnob,
            onLightSurface: isWhiteModeEnabled
        )
    }

    var playheadRearKnobAccent: Color {
        itemColor(
            EditorThemeColorID.playheadRearKnob,
            onLightSurface: isWhiteModeEnabled
        )
    }

    private var usesWarmChrome: Bool {
        LowBlueChromeContract.themes.contains(accentTheme)
    }

    private var softensLargeActions: Bool {
        accentTheme == .neonPulseDark || accentTheme == .electricLimeDark
    }

    private func largeActionFill(_ accent: Color) -> Color {
        guard softensLargeActions else { return accent }
        return EditorThemeSemanticColors.largeActionFill(
            accent: .init(swiftUIColor: accent), panel: .init(swiftUIColor: panelBackground)
        ).swiftUIColor
    }

    var primaryActionFill: Color { largeActionFill(accentPrimary) }
    var primaryActionInk: Color { usesWarmChrome ? panelBackground : accentOnPrimary }

    var playbackPlayAccent: Color {
        guard hasPersonalColors else { return largeActionFill(controlAccentA) }
        return itemColor(EditorThemeColorID.timelinePlayFill, onLightSurface: usesLightControlAppearance)
    }

    func playbackSearchModeAccent(_ mode: PlaybackSearchMode) -> Color {
        if mode == .normal && !hasPersonalColors { return playbackPlayAccent }
        if mode == .fast && usesWarmChrome { return destructiveAccent }
        let themeMode: EditorThemeTransportMode
        let roleID: String
        switch mode {
        case .normal:
            themeMode = .normal
            roleID = EditorThemeRoleID.transportModeNormal
        case .precise:
            themeMode = .precise
            roleID = EditorThemeRoleID.transportModePrecise
        case .fast:
            themeMode = .fast
            roleID = EditorThemeRoleID.transportModeFast
        }
        guard let colorID = themeCatalog.roleBindings[roleID]
            ?? EditorThemePaletteCatalog.bundled.roleBindings[roleID] else {
            assertionFailure("Theme catalog is missing role \(roleID)")
            return .primary
        }
        let reference = themeDefinition.pairedRGB(
            colorID,
            onLightSurface: usesLightControlAppearance
        )
        let background = themeDefinition.rgb(EditorThemeColorID.surfaceTouchWidget)
        return EditorThemeTransportModeColorPolicy.color(
            for: themeMode,
            reference: .init(
                red: Int(reference.red),
                green: Int(reference.green),
                blue: Int(reference.blue),
                alpha: 1_000
            ),
            onLightSurface: usesLightControlAppearance,
            background: .init(
                red: Int(background.red),
                green: Int(background.green),
                blue: Int(background.blue),
                alpha: 1_000
            )
        ).swiftUIColor
    }

    var playbackJumpInk: Color {
        itemColor(
            EditorThemeColorID.timelineJumpInk,
            onLightSurface: usesLightControlAppearance
        )
    }

    var playbackStepInk: Color {
        itemColor(
            EditorThemeColorID.timelineStepInk,
            onLightSurface: usesLightControlAppearance
        )
    }

    func playbackSliceInk(for target: TimelineSliceEditTarget) -> Color {
        itemColor(
            target == .clip
                ? EditorThemeColorID.timelineSliceClipInk
                : EditorThemeColorID.timelineSliceSubtitleInk,
            onLightSurface: usesLightControlAppearance
        )
    }

    func playbackEraseInk(for target: TimelineSliceEditTarget) -> Color {
        itemColor(
            target == .clip
                ? EditorThemeColorID.timelineEraseClipInk
                : EditorThemeColorID.timelineEraseSubtitleInk,
            onLightSurface: usesLightControlAppearance
        )
    }

    var playbackAlignHereInk: Color {
        itemColor(
            EditorThemeColorID.timelineAlignHereInk,
            onLightSurface: usesLightControlAppearance
        )
    }

    var playbackStopAccent: Color {
        guard hasPersonalColors else { return playbackPlayAccent }
        return itemColor(
            EditorThemeColorID.timelinePauseFill,
            onLightSurface: usesLightControlAppearance
        )
    }

    var playbackPlayInk: Color {
        guard hasPersonalColors else { return usesWarmChrome ? panelBackground : Self.opaqueFillInk(on: playbackPlayAccent) }
        return itemColor(
            EditorThemeColorID.timelinePlayInk,
            onLightSurface: usesLightControlAppearance
        )
    }

    var playbackStopInk: Color {
        guard hasPersonalColors else { return playbackPlayInk }
        return itemColor(
            EditorThemeColorID.timelinePauseInk,
            onLightSurface: usesLightControlAppearance
        )
    }

    /// Waveform alone gets a stronger pair: darker on light surfaces, brighter
    /// on dark surfaces. Idle, touch, drag, release and playback stay equal.
    var waveformBlueAccent: Color {
        itemColor(
            EditorThemeColorID.timelineWaveform,
            onLightSurface: isWhiteModeEnabled
        )
    }

    var waveformAccent: Color { waveformBlueAccent }

    var inactiveWaveformAccent: Color { waveformBlueAccent }

    var inactiveClipWaveformSurface: Color {
        waveformBlueAccent.opacity(isWhiteModeEnabled ? 0.10 : 0.055)
    }

    var accentOnPrimary: Color {
        if accentTheme == .pastelMonoLight { return Color(white: 0.94) }
        let key = "\(EditorThemeColorID.accentA).\(isWhiteModeEnabled ? "onLight" : "onDark")"
        return themeDefinition.rgb(key).relativeLuminance > 0.179
            ? Color.black
            : Color.white
    }

    static func opaqueFillInk(on fill: Color) -> Color {
        EditorThemeSemanticColors.opaqueFillInk(on: .init(swiftUIColor: fill)).swiftUIColor
    }

    func chapterCopyColors(isEnabled: Bool) -> (ink: Color, fill: Color) {
        isEnabled ? (accentOnPrimary, accentPrimaryStrongFill) : (secondaryText, surfaceRecessed)
    }

    var accentPrimarySoftFill: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.08)
            : darkAccent.opacity(0.08)
    }

    var selectedSubtitleSegmentFill: Color {
        if hasPersonalColors {
            return itemColor(EditorThemeColorID.timelineSubtitleSelectionFill, onLightSurface: isWhiteModeEnabled)
                .opacity(EditorThemeSemanticColors.editorSelectionOpacity)
        }
        return accentPrimary.opacity(EditorThemeSemanticColors.editorSelectionOpacity)
    }

    /// The outline that identifies a SELECTED subtitle block. Its fill sits
    /// within a wash of the lane, so this stroke is what the 3:1 graphic bar
    /// actually applies to — the same argument `inactiveSegmentStroke` carries
    /// for unselected blocks. Every surface that draws a selected segment (the
    /// interactive block, the resolver-driven chrome overlay and the retained
    /// vector layer) must read this one token.
    var selectedSubtitleSegmentStroke: Color {
        guard hasPersonalColors else { return accentPrimary }
        return itemColor(EditorThemeColorID.timelineSubtitleSelectionStroke, onLightSurface: isWhiteModeEnabled)
    }

    var subtitleMoveModeControlFill: Color {
        EditorThemeSemanticColors.subtitleMoveModeControlFill(
            usesLightAppearance: usesLightControlAppearance
        ).swiftUIColor
    }

    var subtitleMoveModeControlInk: Color {
        EditorThemeSemanticColors.subtitleMoveModeControlInk(
            usesLightAppearance: usesLightControlAppearance
        ).swiftUIColor
    }

    var subtitleMoveModeEditorBackground: Color {
        EditorThemeSemanticColors.subtitleMoveModeEditorBackground(
            usesLightAppearance: isWhiteModeEnabled
        ).swiftUIColor
    }

    var subtitleMoveModeEditorRowFill: Color {
        EditorThemeSemanticColors.subtitleMoveModeEditorRowFill(
            usesLightAppearance: isWhiteModeEnabled
        ).swiftUIColor
    }

    var selectedGapFill: Color {
        EditorThemeSemanticColors.selectedGapFill(
            usesLightAppearance: isWhiteModeEnabled
        ).swiftUIColor
    }

    /// White mode renders this at full strength: any alpha wash toward a light
    /// background both drops the fill under 3:1 and drops the `accentOnPrimary`
    /// label on top of it under 4.5:1.
    var accentPrimaryStrongFill: Color {
        accentPrimary
    }

    var accentPrimaryBorder: Color {
        accentPrimary
    }

    var accentPrimaryStroke: Color {
        accentPrimary
    }

    var selectedGapStroke: Color {
        EditorThemeSemanticColors.selectedGapStroke(
            usesLightAppearance: isWhiteModeEnabled
        ).swiftUIColor
    }

    var subtitleEditorSelectionFill: Color {
        guard hasPersonalColors else {
            return accentPrimary.opacity(EditorThemeSemanticColors.editorSelectionOpacity)
        }
        let base = itemColor(
            EditorThemeColorID.subtitleEditorSelectionFill,
            onLightSurface: isWhiteModeEnabled
        )
        return isWhiteModeEnabled ? base.opacity(0.26) : base.opacity(0.24)
    }

    var subtitleEditorSelectionStroke: Color {
        guard hasPersonalColors else { return accentPrimary }
        let stroke = itemColor(
            EditorThemeColorID.subtitleEditorSelectionStroke,
            onLightSurface: isWhiteModeEnabled
        )
        // A custom stroke can clear the panel but disappear on the tinted side.
        let panel = EditorThemeColorMath.QuantizedColor(swiftUIColor: panelBackground)
        let selected = EditorThemeColorMath.composite(.init(swiftUIColor: subtitleEditorSelectionFill), over: panel)
        let surfaces = [panel, selected, .init(swiftUIColor: toolbarBackground)]
        for candidate in [stroke, accentPrimary] {
            let ink = EditorThemeColorMath.QuantizedColor(swiftUIColor: candidate)
            if surfaces.allSatisfy({
                EditorThemeColorMath.contrastRatio(of: ink, on: $0) >= EditorThemeContrastPolicy.nonTextMinimum
            }) { return candidate }
        }
        return primaryText
    }

    var selectedTimeText: Color {
        let ink = accentPrimary
        let selected = EditorThemeColorMath.composite(
            .init(swiftUIColor: subtitleEditorSelectionFill), over: .init(swiftUIColor: panelBackground)
        )
        return EditorThemeSemanticColors.isReadableText(.init(swiftUIColor: ink), on: selected)
            ? ink : primaryText
    }

    var controlValueText: Color {
        let ink = controlAccentA
        let value = EditorThemeColorMath.QuantizedColor(swiftUIColor: ink)
        return EditorThemeSemanticColors.isReadableText(value, on: .init(swiftUIColor: controlIslandBackground))
            && EditorThemeSemanticColors.isReadableText(value, on: .init(swiftUIColor: touchWidgetBase))
            ? ink : controlIslandPrimaryText
    }

    var subtitleEditorSilenceAddActive: Color {
        guard hasPersonalColors else { return secondaryText }
        return itemColor(
            EditorThemeColorID.subtitleEditorSilenceAddActive,
            onLightSurface: isWhiteModeEnabled
        )
    }

    var subtitleEditorSilenceAddInactive: Color {
        itemColor(
            EditorThemeColorID.subtitleEditorSilenceAddInactive,
            onLightSurface: isWhiteModeEnabled
        )
    }

    var timelineSilenceAddAccent: Color {
        itemColor(
            EditorThemeColorID.timelineSilenceAdd,
            onLightSurface: isWhiteModeEnabled
        )
    }

    var timelineSilenceAddInactiveAccent: Color {
        itemColor(
            EditorThemeColorID.timelineSilenceAddInactive,
            onLightSurface: isWhiteModeEnabled
        )
    }

    var timelineFitDurationAccent: Color {
        itemColor(
            EditorThemeColorID.timelineFitDuration,
            onLightSurface: usesLightControlAppearance
        )
    }

    var accentPrimaryOutline: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.38)
            : darkAccent.opacity(0.34)
    }

    var accentTrackpadTouchFill: Color {
        if accentTheme.appearanceFamily == .split {
            return controlAccentA.opacity(accentTheme.usesDarkTouchWidgetAppearance ? 0.34 : 0.16)
        }
        return isWhiteModeEnabled
            ? accentPrimary.opacity(0.16)
            : darkAccent.opacity(0.22)
    }

    var accentTrackpadTouchStroke: Color {
        if accentTheme.appearanceFamily == .split {
            return controlAccentA.opacity(0.98)
        }
        return isWhiteModeEnabled
            ? accentPrimary
            : darkAccent.opacity(0.90)
    }

    /// Trackpad surface. Split themes intentionally diverge here: the editor
    /// stays light while this one interaction surface stays dark.
    var touchWidgetBase: Color { surfaceDesign.touchWidget }

    var hasSplitControlAppearance: Bool {
        accentTheme.appearanceFamily == .split
    }

    /// True only for the three light-upper/dark-lower split palettes. Reverse
    /// split palettes share the same direct-control routing with light ink.
    var usesDarkControlAppearance: Bool {
        accentTheme.usesDarkTouchWidgetAppearance
    }

    var usesLightControlAppearance: Bool {
        hasSplitControlAppearance ? !usesDarkControlAppearance : isWhiteModeEnabled
    }

    /// Lower/direct-control polarity for split themes. Solid themes resolve to
    /// the same HEX as their upper editor, while split themes use the catalog's
    /// matching on-light/on-dark variant.
    var controlAccentA: Color {
        roleColor(
            EditorThemeRoleID.selection,
            onLightSurface: usesLightControlAppearance
        )
    }

    var controlAccentB: Color {
        roleColor(
            EditorThemeRoleID.secondaryAction,
            onLightSurface: usesLightControlAppearance
        )
    }

    /// Stable semantic ink for the selected card in clip-reorder mode. It is
    /// sourced from each theme's authored selection role, so the thumbnail
    /// view never branches on a theme name or embeds an RGB value.
    var clipReorderSelectionAccent: Color {
        roleColor(
            EditorThemeRoleID.selection,
            onLightSurface: usesLightControlAppearance
        )
    }

    /// UIKit keyboards do not inherit SwiftUI's surface colors. Keep their
    /// appearance on the same contract as the editor: dark editors get the
    /// dark keyboard, white editors get the light keyboard, and split themes
    /// follow the touch-widget surface the user is actively manipulating.
    var usesDarkSoftwareKeyboardAppearance: Bool {
        hasSplitControlAppearance
            ? usesDarkControlAppearance
            : !isWhiteModeEnabled
    }

    var bottomMenuBackground: Color {
        hasSplitControlAppearance ? touchWidgetBase : panelBackground
    }

    var controlIslandBackground: Color {
        hasSplitControlAppearance ? touchWidgetBase : toolbarBackground
    }

    var controlIslandPrimaryText: Color {
        guard hasSplitControlAppearance else { return primaryText }
        return usesDarkControlAppearance
            ? Color.white.opacity(0.96)
            : Color(red: 0.08, green: 0.11, blue: 0.18).opacity(0.96)
    }

    /// Queue filenames sit on the control island, including the lower surface
    /// of split themes. Resolve their authored light/dark pair for that surface.
    var queueCompletedFilename: Color {
        stateColor(
            EditorThemeColorID.stateQueueFilenameCompleted,
            onLightSurface: usesLightControlAppearance
        )
    }

    var queueFailedFilename: Color {
        stateColor(
            EditorThemeColorID.stateQueueFilenameFailed,
            onLightSurface: usesLightControlAppearance
        )
    }

    var queueNoSpeechFilename: Color {
        stateColor(
            EditorThemeColorID.stateQueueFilenameNoSpeech,
            onLightSurface: usesLightControlAppearance
        )
    }

    /// UXD015H-A: the split washes below keep their authored opacity as a
    /// floor and rise only as far as the lower surface needs to clear the
    /// WCAG bar (4.5:1 caption text, 3:1 control outline). Measured before:
    /// muted 2.54-4.18:1 and outline 1.51-1.78:1 on all twelve split themes.
    var controlIslandMutedText: Color {
        guard hasSplitControlAppearance else { return mutedText }
        return splitControlWash(authoredOpacity: usesDarkControlAppearance ? 0.42 : 0.52, minimumRatio: EditorThemeContrastPolicy.textMinimum)
    }

    /// White on a dark lower surface, black on a light one, at the smallest
    /// opacity (never below the authored one) that clears `minimumRatio`.
    private func splitControlWash(authoredOpacity: Double, minimumRatio: Double) -> Color {
        let ink: EditorThemeColorMath.QuantizedColor = usesDarkControlAppearance
            ? .init(red: 255, green: 255, blue: 255, alpha: 1_000)
            : .init(red: 0, green: 0, blue: 0, alpha: 1_000)
        let surface = themeDefinition.rgb(EditorThemeColorID.surfaceTouchWidget)
        let opacity = EditorThemeContrastPolicy.minimumOpacity(
            of: ink,
            over: .init(red: Int(surface.red), green: Int(surface.green), blue: Int(surface.blue), alpha: 1_000),
            minimumRatio: minimumRatio,
            authoredOpacity: authoredOpacity
        )
        return (usesDarkControlAppearance ? Color.white : Color.black).opacity(opacity)
    }

    var controlIslandDivider: Color {
        guard hasSplitControlAppearance else { return divider }
        return usesDarkControlAppearance
            ? Color.white.opacity(0.16)
            : Color.black.opacity(0.16)
    }

    var controlIslandSubtleFill: Color {
        guard hasSplitControlAppearance else { return subtleControlFill }
        return usesDarkControlAppearance
            ? Color.white.opacity(0.06)
            : Color.black.opacity(0.05)
    }

    var controlIslandSubtleStroke: Color {
        guard hasSplitControlAppearance else { return subtleControlStroke }
        return splitControlWash(authoredOpacity: 0.18, minimumRatio: EditorThemeContrastPolicy.nonTextMinimum)
    }

    var controlIslandSelectedFill: Color {
        hasSplitControlAppearance ? controlAccentA.opacity(0.18) : selectedControlFill
    }

    /// Owner (667): "스크롤 배경은 터치패드 배경으로 전부 변경" — every
    /// scrollable working surface reads as the same material as the timeline
    /// trackpad instead of picking up whatever panel/popup/wash it happened to
    /// sit on.
    ///
    /// Light and split scroll areas use the light surface in their theme ramp.
    /// Dark call sites retain their local surface so established timeline
    /// layering remains intact.
    func scrollSurface(replacingDark darkSurface: Color) -> Color {
        guard isWhiteModeEnabled else { return darkSurface }
        return hasSplitControlAppearance ? surfaceDesign.scroll : touchWidgetBase
    }

    /// Owner (667): "화이트 모드에서 ㄴ 핸들은 전부 흰색으로 통일".
    ///
    /// The three ㄴ handles ride the *video's* own corner, not the chrome
    /// panel, so the light-mode ink that used to be multiplied over them made
    /// them a dark navy against video while the identical shape stayed white
    /// in dark mode. They are one control with one color; the drop shadow the
    /// call sites carry is what separates it from the frame, which is why this
    /// token is deliberately outside the surface-contrast audits.
    var layoutCornerHandleStroke: Color {
        if accentTheme == .pastelMonoLight { return Color(white: 0.94) }
        return isWhiteModeEnabled
            ? Color.white
            : Color.white.opacity(0.85)
    }

    var touchWidgetBorder: Color {
        if accentTheme.appearanceFamily == .split {
            return splitControlWash(authoredOpacity: 0.48, minimumRatio: EditorThemeContrastPolicy.nonTextMinimum)
        }
        return isWhiteModeEnabled
            ? border
            : Color.white.opacity(0.48)
    }

    var trackpadDot: Color {
        if accentTheme.appearanceFamily == .split {
            return accentTheme.usesDarkTouchWidgetAppearance
                ? Color(white: 0.82, opacity: 0.30)
                : Color(white: 0.26, opacity: 0.26)
        }
        return isWhiteModeEnabled
            ? Color(white: 0.34, opacity: 0.36)
            : Color(white: 0.76, opacity: 0.18)
    }

    var rowAlternateFill: Color {
        isWhiteModeEnabled ? toolbarBackground : panelBackgroundAlt
    }

    var rowSelectionFill: Color {
        selectedSubtitleSegmentFill
    }

    var rowBaseText: Color { primaryText }

    var gapStroke: Color {
        accentTheme == .pastelMonoLight ? primaryText : Color.black
    }

    var inactiveSegmentFill: Color {
        isWhiteModeEnabled ? surfaceRecessed : toolbarBackground
    }

    /// The inactive subtitle-segment fill is almost the background, so this
    /// stroke is the only thing that delimits a subtitle block: 3:1 applies.
    var inactiveSegmentStroke: Color {
        border
    }

    var subtleControlFill: Color {
        toolbarBackground
    }

    /// Same argument as `inactiveSegmentStroke`: the subtle control's fill is
    /// within a hair of the panel, so the outline identifies the control.
    var subtleControlStroke: Color {
        border
    }

    var badgeBackground: Color {
        toolbarBackground
    }

    var badgeShadow: Color {
        .clear
    }

    // MARK: - Taption Studio Soft decorative surfaces

    /// Raised card material for Home, settings groups and non-modal editor
    /// chrome. It stays inside the selected theme family; accents and semantic
    /// warning colors remain unchanged.
    var cardBackground: Color {
        popupBackground
    }

    /// Warm themes keep folder labels in the same family as the panel.
    var recentProjectGroupIcon: Color {
        if usesWarmChrome { return accentPrimary }
        return stateColor(
            EditorThemeColorID.stateProjectGroupIcon,
            onLightSurface: isWhiteModeEnabled
        )
    }

    /// Low-emphasis outline used only where shape needs separation. Functional
    /// focus, selection and warning borders continue to use their stronger
    /// semantic tokens.
    /// Owner batch 2026-08-04 #9a: panel separation reads as brightness steps,
    /// not lines — the hairline alpha is stepped down (0.10 → 0.08/0.06) so
    /// the surface ramp does the separating. Decorative token; exempt from
    /// WCAG 1.4.11 (see EditorChromePaletteWhiteModeContrastTests).
    /// DESIGNREF1130 (Linear reference): dark cards carry a visible 1pt
    /// hairline (0.06 → 0.08) so the hairline, not the drop shadow, lifts
    /// the card off the darker surface ladder.
    var cardBorder: Color {
        isWhiteModeEnabled
            ? Color.black.opacity(0.08)
            : Color.white.opacity(0.08)
    }

    /// Decorative separator for cards and control islands. Timeline boundaries
    /// deliberately continue to use `border`, `divider` and segment strokes.
    /// Owner batch 2026-08-04 #9a: stepped down with `cardBorder` above so
    /// nested groups also separate by brightness step.
    var decorativeDivider: Color {
        isWhiteModeEnabled
            ? Color.black.opacity(0.07)
            : Color.white.opacity(0.06)
    }

    /// Filled selected state for segmented controls and compact tool buttons.
    var selectedControlFill: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.14)
            : accentPrimary.opacity(0.18)
    }

    /// Marker previews are informational chrome; destructive red remains
    /// reserved for delete and error actions.
    var markerInformationAccent: Color {
        infoAccentColor
    }

    // MARK: - Timeline marker content roles

    /// Marker flags communicate persisted content, not the selected theme's
    /// primary accent.  Keeping the four roles here gives dark, light and
    /// split themes one contrast-reviewed owner while preserving the semantic
    /// red / blue / yellow / green meaning across every marker surface.
    var markerUnannotatedAccent: Color {
        destructiveAccent
    }

    var markerChapterAccent: Color {
        if accentTheme == .pastelMonoLight { return accentPrimary }
        return isWhiteModeEnabled
            ? Color(red: 0.00, green: 0.29, blue: 0.74)
            : Color(red: 0.32, green: 0.65, blue: 1.00)
    }

    var markerMemoAccent: Color {
        if accentTheme == .pastelMonoLight { return accentSecondary }
        return isWhiteModeEnabled
            ? Color(red: 0.56, green: 0.38, blue: 0.00)
            : Color(red: 1.00, green: 0.80, blue: 0.24)
    }

    var markerChapterAndMemoAccent: Color {
        if accentTheme == .pastelMonoLight { return primaryText }
        return isWhiteModeEnabled
            ? Color(red: 0.00, green: 0.42, blue: 0.20)
            : Color(red: 0.29, green: 0.84, blue: 0.49)
    }

    func markerFlagAccent(for contentKind: TimelineMarkerContentKind) -> Color {
        switch contentKind {
        case .unannotated:
            markerUnannotatedAccent
        case .chapter:
            markerChapterAccent
        case .memo:
            markerMemoAccent
        case .chapterAndMemo:
            markerChapterAndMemoAccent
        }
    }

    /// Warning preview cards intentionally dim their own raised surface to
    /// 70%, rather than borrowing a generic black scrim.  The role keeps text
    /// contrast and theme ownership intact in white, dark and split modes.
    var warningPreviewDimmedBackground: Color {
        popupBackground.opacity(0.70)
    }

    /// DESIGNREF1130 (Linear reference): on dark surfaces depth comes from
    /// the surface step plus `cardBorder`, so the card shadow is quieter
    /// (0.30 → 0.16). Light surfaces keep their shadow.
    var floatingCardShadow: Color {
        Color.black.opacity(isWhiteModeEnabled ? 0.12 : 0.16)
    }

    // MARK: - Legacy white-on-dark chrome

    /// Chrome written before the palette existed reads `Color.white.opacity(x)`
    /// on a dark surface. On a light surface that is invisible.
    ///
    /// `chromeInk` is for FOREGROUND use — text, glyphs, strokes. Dark mode
    /// returns exactly the original literal, byte-identical; white mode returns
    /// the ink-side equivalent. The two sides are not symmetric (black ink needs
    /// more coverage than a white wash to reach the same weight), so white mode
    /// applies one monotone curve: relative emphasis order is preserved, and
    /// everything the original used as body text lands above 4.5:1.
    func chromeInk(_ darkWashOpacity: Double) -> Color {
        isWhiteModeEnabled
            ? Color.black.opacity(Self.inkOpacityOnLight(forWhiteWash: darkWashOpacity))
            : Color.white.opacity(darkWashOpacity)
    }

    /// `chromeWash` is the BACKGROUND counterpart — the faint surface tints that
    /// separate a row or a control from its panel. These must stay faint, so
    /// they scale rather than follow the ink curve.
    func chromeWash(_ darkWashOpacity: Double) -> Color {
        isWhiteModeEnabled
            ? Color.black.opacity(darkWashOpacity * 0.9)
            : Color.white.opacity(darkWashOpacity)
    }

    /// The third role a legacy `Color.white.opacity(x)` plays on a dark popup:
    /// the 1pt outline that delimits a field or a button. `chromeInk` is tuned
    /// for TEXT weight and lands these at 2.4:1 on a light popup, under the
    /// 1.4.11 graphic bar, so outlines resolve to the control stroke instead.
    /// Dark returns the literal unchanged.
    func chromeOutline(_ darkWashOpacity: Double) -> Color {
        isWhiteModeEnabled
            ? subtleControlStroke
            : Color.white.opacity(darkWashOpacity)
    }

    /// Shared popup action focus/press ink, resolved from the live built-in or
    /// custom theme. Color arithmetic stays in the UI-free theme package.
    func popupButtonSelectionStroke(on buttonFill: Color) -> Color {
        EditorThemeSemanticColors.popupButtonSelectionStroke(
            buttonFill: .init(swiftUIColor: buttonFill),
            popupSurface: .init(swiftUIColor: popupBackground),
            paletteColors: Set(themeDefinition.colors.values).sorted().compactMap {
                try? EditorThemeRGB(hex: $0)
            },
            requiresLowBlue: LowBlueChromeContract.themes.contains(accentTheme)
        ).swiftUIColor
    }

    static func inkOpacityOnLight(forWhiteWash darkWashOpacity: Double) -> Double {
        min(1.0, max(0.0, darkWashOpacity) * 0.72 + 0.22)
    }

    // MARK: - Legacy chrome adapters

    /// A chip-shaped control that sits ON editor chrome (the video top rail) or
    /// inside a palette-backed panel: `Canvas`, `Adjust`, the canvas numeric
    /// fields. The old opacity argument is retained at call sites while every
    /// appearance now resolves through the semantic toolbar surface.
    func chromeChipSurface(darkBlackWash _: Double) -> Color {
        isWhiteModeEnabled ? popupBackground : subtleControlFill
    }

    /// A nested well inside a palette-backed panel (the canvas-size editor
    /// group). Reads as carved-in against the light panel instead of as a hole.
    func chromeWellSurface(darkBlackWash _: Double) -> Color { surfaceRecessed }

    /// The 1pt outline of a `chromeChipSurface` / `chromeWellSurface`. Those
    /// fills sit within a hair of their host surface in white mode, so the
    /// outline is the only thing that identifies the control and the 3:1
    /// graphic bar applies to it. The semantic stroke already clears that bar
    /// on both light and dark surface ramps.
    func chromeControlBorder(darkBorderWash _: Double) -> Color { subtleControlStroke }

    /// Active/selected chips use the full semantic accent in every mode.
    var chromeChipActiveSurface: Color { accentPrimaryStrongFill }

    /// Boundary arrows have their own authored leaves. They initially match
    /// the shared red family but can be tuned without recoloring diamonds,
    /// silence segments or editor controls.
    var boundaryArrowFill: Color {
        itemColor(
            EditorThemeColorID.boundaryArrowSelected,
            onLightSurface: isWhiteModeEnabled
        )
    }

    var boundaryArrowIdleFill: Color {
        itemColor(
            EditorThemeColorID.boundaryArrowIdle,
            onLightSurface: isWhiteModeEnabled
        )
    }

    var boundaryArrowStroke: Color {
        itemColor(
            EditorThemeColorID.boundaryArrowStroke,
            onLightSurface: isWhiteModeEnabled
        )
        .opacity(0.92)
    }

    var subtitleEditorCloseAccent: Color {
        guard hasPersonalColors else { return secondaryText }
        return itemColor(
            EditorThemeColorID.subtitleEditorClose,
            onLightSurface: isWhiteModeEnabled
        )
    }

    var videoCanvasCloseAccent: Color {
        itemColor(
            EditorThemeColorID.videoCanvasClose,
            onLightSurface: isWhiteModeEnabled
        )
    }

    // MARK: - Speaker slot chrome

    /// Chrome hex for a stored `SpeakerSlot.colorHex`. Views must route the
    /// speaker badge through this instead of the stored hex, which stays the
    /// persisted SRT/subtitle-style identity.
    func speakerSlotChromeHex(for storedHex: String) -> String {
        SpeakerSlotChromePalette.chromeHex(for: storedHex, isWhiteModeEnabled: isWhiteModeEnabled)
    }

    var speakerSlotUnassignedChrome: Color {
        SpeakerSlotChromePalette.unassignedChrome(isWhiteModeEnabled: isWhiteModeEnabled)
    }

    var speakerSlotUnassignedGlyph: Color {
        SpeakerSlotChromePalette.unassignedGlyph(isWhiteModeEnabled: isWhiteModeEnabled)
    }

    var speakerSlotUnmappedChrome: Color {
        SpeakerSlotChromePalette.unmappedSpeakerChrome(isWhiteModeEnabled: isWhiteModeEnabled)
    }

    // MARK: - Transport pencil ink

    /// Normal and edit mode are independently authored contrasting inks. The
    /// palette keeps the mode change obvious without imposing a global red.
    var pencilNormalInk: Color {
        itemColor(
            EditorThemeColorID.timelineEditInactive,
            onLightSurface: usesLightControlAppearance
        )
    }

    var pencilEditInk: Color {
        itemColor(
            EditorThemeColorID.timelineEditActive,
            onLightSurface: usesLightControlAppearance
        )
    }
}

// MARK: - Pencil ink policy

/// Owner (2026-08-04): "연필 아이콘은 화이트, 다크, 반반 테마에서 각각의 테마에서
/// 사용 빈도가 가장 낮은 두가지 색으로 적용. 일반, 편집 모드를 두가지 색으로 구분."
///
/// Owner (2026-08-05, build-36 device pass) — SUPERSEDES the color choice
/// above: "연필 아이콘 색 — 되는데 색상을 전체가 파랑 톤이면 파랑색 들어 갔는데
/// 보색으로 넣어."
///
/// The frequency rule shipped and worked, and that is precisely how it failed:
/// the two least-used colors of a blue-toned theme are still blue, so the
/// pencil sank into the tone it was supposed to stand out from. Rarity is not
/// separation. The new rule keeps everything the owner asked for on 08-04 (one
/// pair per theme, out of that theme's own world, two modes told apart by
/// color) and replaces only WHICH two: the ink is now chosen against the
/// theme's overall tone rather than against a usage histogram.
///
/// The transport pencil (`button.video.editSubtitle`) is the one control whose
/// OWN color carries the mode: normal mode paints `pencilNormalInk`, edit mode
/// paints `pencilEditInk`.
///
/// The policy is stated as numbers so it can be pinned rather than eyeballed:
///
/// 1. USAGE FREQUENCY — every zero-argument `Color` role of
///    `EditorChromePalette` (surfaces, borders, text, accents; `roleColors(of:)`
///    is the whole list, in declaration order) is resolved to 8-bit sRGB plus
///    per-mille alpha. Roles that resolve to the same quantized value ARE the
///    same color, and that color's usage count is how many roles land on it.
///    Quantizing is what makes "the same color" a measurement instead of a
///    `Color` identity comparison, which would treat `Color(red: 0.25, …)` and
///    the identical `Color(red: 64 / 255, …)` as two different colors. The
///    histogram no longer picks the ink, but it still reports it.
///
/// 2. DOMINANT TONE — "전체" is what the eye reads as the app's color, which is
///    the large painted areas, not the semantic accents: `toneSurfaceRoleNames`
///    names those roles, resolved out of the SAME role table so there is one
///    place a palette role can go missing. Each is weighted by its chroma
///    (`max-min`), and because a color that several roles land on is visited
///    once per role, the sum is usage-weighted by construction. Summing them as
///    unit vectors on the hue circle and dividing by the role count gives a
///    single `strength`: high only when the surfaces are both tinted AND agree
///    on a hue. Below `minimumDominantToneStrength` the theme has no tone to
///    complement — a genuinely neutral palette — and rule 5 stands unchanged.
///
/// 3. COMPLEMENT — `dominant + 180`, then, for the two `LowBlueChromeContract`
///    themes only, clamped into the warm arc. Their whole point is that no
///    chrome may cross into blue, and the complement of amber is exactly blue,
///    so the target is pulled back to the nearer arc end (90 degrees for an
///    amber dominant — as far from the tone as the eye-strain contract allows)
///    and every resulting ink is re-checked with `satisfies(...)`. A clamped
///    theme that cannot produce a contract-safe ink falls to rule 5 rather than
///    shipping blue.
///
/// 4. SELECT — candidates are the opaque colors of rule 1 that carry a hue at
///    all (`minimumInkChroma`; a near-grey has no hue and cannot be anyone's
///    complement), restricted to `complementaryToleranceDegrees` of the target
///    and ranked by hue distance to it, ties on declaration index. Walk that
///    ranking and take the first two that both clear WCAG 2.1 1.4.11's 3:1
///    graphic bar against the surface the pencil sits on —
///    `controlIslandBackground`, the transport pill's own fill — and that are
///    at least `minimumInkChannelDistance` (64 of 255, a quarter of one
///    channel's range) apart from each other on their strongest channel. The
///    max-channel distance is deliberately the crude measure rather than ΔE:
///    it is exactly reproducible from the reported hex pair.
///
///    If the palette simply has nothing near its own complement — which is
///    common, since a palette is usually built AROUND its tone — the pair is
///    SYNTHESIZED at the target hue instead, at the theme's own mean chromatic
///    saturation, with the two values taken off one descending ladder so the
///    two modes are one hue at two brightnesses. Synthesis is what makes the
///    owner's instruction achievable at all; without it "보색" would silently
///    degrade to "whatever was least used", which is the bug being fixed.
///
/// 5. FALLBACK — a theme with no dominant tone, or one where neither a picked
///    nor a synthesized complementary pair clears the two gates, keeps the
///    08-04 behavior: the frequency ranking, and below that its accent pair
///    (`accentPrimary` / `accentSecondary`) with `usedFallback`. Every step is
///    reported in `Selection.source` so the fifteen-theme table records which
///    rule actually answered.
///
/// The whole table is computed once per process, for all fifteen themes, on
/// first read — not per frame and not per palette value.
nonisolated enum EditorPencilInkPolicy {
    /// WCAG 2.1 1.4.11: an icon is a graphic, not text.
    static let graphicContrastMinimum = 3.0

    /// 8-bit sRGB max-channel distance floor between the two inks.
    static let minimumInkChannelDistance = 64

    /// How far off the exact complement an ink may still sit and count as one.
    /// 45 degrees each way is the split-complementary band: wide enough that a
    /// palette which already carries an opposing family gets to use its own
    /// color, narrow enough that nothing adjacent to the tone can qualify.
    static let complementaryToleranceDegrees = 45.0

    /// A candidate below this chroma is a grey. Greys have no hue, so they can
    /// neither be nor fail to be a complement — they are simply not candidates.
    static let minimumInkChroma = 0.10

    /// Chroma-weighted hue agreement below which a palette has no tone at all.
    ///
    /// Deliberately far below every shipped theme (the lowest measures 0.0124,
    /// the highest 0.1573). An earlier 0.03 sat inside a dense cluster —
    /// 0.0284, 0.0288, 0.0291, 0.0333 — where five thousandths of chroma
    /// decided whether a theme got a completely different pencil. A threshold
    /// that lands in the middle of the data is a coin toss, not a measurement.
    /// This one only answers "is this palette literally colorless", which is
    /// the single case the owner's "전체가 파랑 톤이면" cannot speak to.
    static let minimumDominantToneStrength = 0.005

    /// Saturation band for a synthesized ink, so a pastel theme does not get a
    /// fluorescent pencil and a vivid one does not get a muddy one.
    static let syntheticSaturationRange = 0.45...0.95

    /// What a synthesized ink aims for before it settles for
    /// `graphicContrastMinimum`. Not a new contract — the 3:1 bar is still the
    /// only thing enforced — just a preference so the pencil is not parked on
    /// the legal minimum when the same hue had a more legible value available.
    static let syntheticPreferredContrast = 4.5

    /// Value ladder for a synthesized ink, walked brightest-first. Coarse on
    /// purpose: the pair has to be reproducible from the reported hex, and a
    /// finer step would only move the result by less than one 8-bit level.
    static let syntheticValueLadder: [Double] = stride(from: 1.0, through: 0.15, by: -0.05).map { $0 }

    /// The roles that paint the app's large areas — what "전체" means when the
    /// owner calls a theme blue-toned. Semantic accents (error, warning,
    /// marker, waveform, selection) are deliberately absent: they are spread
    /// around the wheel on purpose and would cancel each other out, and they
    /// are not what gives a theme its cast.
    static let toneSurfaceRoleNames: [String] = [
        "appBackground",
        "topMenuBarBackground",
        "panelBackground",
        "surfaceRecessed",
        "toolbarBackground",
        "panelBackgroundAlt",
        "popupBackground",
        "floatingPopupSurface",
        "bottomMenuBackground",
        "controlIslandBackground",
        "cardBackground",
        "rowAlternateFill"
    ]

    /// Colors that already MEAN something on a timeline surface. The pencil may
    /// not borrow them: an icon that is exactly the chapter-marker blue, the
    /// waveform, the destructive red or the playhead is a false signal, however
    /// well it contrasts.
    ///
    /// The 08-04 frequency rule never reached these — they are not the rarest
    /// colors in any theme. The 08-05 complementary rule aims straight at them,
    /// because on a warm-toned palette the marker and waveform blues are often
    /// the ONLY colors on the opposite side of the wheel. Measured before this
    /// list existed: `sageStudio`, `warmSand` and `lavenderFog` all resolved to
    /// the identical pair `#004ABD` + `#40699E` — one theme's chapter marker
    /// and waveform, issued as three themes' pencils.
    static let reservedSignalRoleNames: Set<String> = [
        "markerInformationAccent",
        "markerUnannotatedAccent",
        "markerChapterAccent",
        "markerMemoAccent",
        "markerChapterAndMemoAccent",
        "waveformBlueAccent",
        "waveformAccent",
        "inactiveWaveformAccent",
        "inactiveClipWaveformSurface",
        "destructiveAccent",
        "accentAlert",
        "playheadRestingAccent",
        "playheadMovingAccent",
        "playbackPlayAccent",
        "playbackStopAccent",
        "playbackPlayInk",
        "playbackStopInk",
        "playheadTailAccent",
        "playheadFrontKnobAccent",
        "playheadRearKnobAccent",
        "subtitleEditorSilenceAddActive",
        "subtitleEditorSilenceAddInactive",
        "subtitleEditorSelectionFill",
        "subtitleEditorSelectionStroke",
        "subtitleEditorCloseAccent",
        "videoCanvasCloseAccent",
        "timelineSilenceAddAccent",
        "timelineSilenceAddInactiveAccent",
        "timelineFitDurationAccent",
        "boundaryArrowFill",
        "boundaryArrowIdleFill",
        "boundaryArrowStroke",
        "selectedGapFill",
        "selectedGapStroke",
        "selectedSubtitleSegmentFill",
        "selectedSubtitleSegmentStroke"
    ]

    /// Which rule actually produced a pair. Recorded rather than inferred, so
    /// the pinned table shows when a theme stopped being able to answer the
    /// owner's 08-05 instruction.
    enum SelectionSource: String, Sendable {
        /// Rule 4, from the theme's own palette.
        case complementaryPalette
        /// Rule 4, synthesized at the target hue.
        case complementarySynthetic
        /// Rule 5, the superseded 08-04 frequency ranking.
        case frequency
    }

    struct RoleColor {
        let role: String
        let color: Color
    }

    /// Quantized sRGB. `red`/`green`/`blue` are 0...255, `alpha` is 0...1000.
    /// Owned by `TaptionThemeKit.EditorThemeColorMath`, together with every
    /// arithmetic step below that is a number rather than a palette lookup.
    typealias Components = EditorThemeColorMath.QuantizedColor

    struct Candidate: Equatable {
        let role: String
        let color: Color
        let components: Components
        let usageCount: Int
        let declarationIndex: Int
    }

    struct Selection {
        let normalInk: Color
        let editInk: Color
        let normalRole: String
        let editRole: String
        let normalHex: String
        let editHex: String
        let normalUsageCount: Int
        let editUsageCount: Int
        let normalContrast: Double
        let editContrast: Double
        let inkChannelDistance: Int
        let usedFallback: Bool
        var source: SelectionSource = .frequency
    }

    // MARK: Role table

    /// Every zero-argument `Color` role of `EditorChromePalette`, in
    /// declaration order. Parameterized roles (`chromeInk(_:)`,
    /// `scrollSurface(replacingDark:)`, `markerFlagAccent(for:)` …) are not
    /// listed: they have no single value for a theme. `pencilNormalInk` and
    /// `pencilEditInk` are deliberately absent — they are this table's output.
    ///
    /// `EditorPencilInkPolicyTests` re-derives this list from the source file,
    /// so a new role that is not added here fails the suite instead of silently
    /// skewing the frequency count.
    static func roleColors(of palette: EditorChromePalette) -> [RoleColor] {
        [
            RoleColor(role: "appBackground", color: palette.appBackground),
            RoleColor(role: "topMenuBarBackground", color: palette.topMenuBarBackground),
            RoleColor(role: "panelBackground", color: palette.panelBackground),
            RoleColor(role: "surfaceRecessed", color: palette.surfaceRecessed),
            RoleColor(role: "globalCanvasBackground", color: palette.globalCanvasBackground),
            RoleColor(role: "toolbarBackground", color: palette.toolbarBackground),
            RoleColor(role: "panelBackgroundAlt", color: palette.panelBackgroundAlt),
            RoleColor(role: "border", color: palette.border),
            RoleColor(role: "divider", color: palette.divider),
            RoleColor(role: "primaryText", color: palette.primaryText),
            RoleColor(role: "secondaryText", color: palette.secondaryText),
            RoleColor(role: "mutedText", color: palette.mutedText),
            RoleColor(role: "faintText", color: palette.faintText),
            RoleColor(role: "overlayScrim", color: palette.overlayScrim),
            RoleColor(role: "popupBackground", color: palette.popupBackground),
            RoleColor(role: "popupBorder", color: palette.popupBorder),
            RoleColor(role: "floatingPopupSurface", color: palette.floatingPopupSurface),
            RoleColor(role: "accentPrimary", color: palette.accentPrimary),
            RoleColor(role: "accentSecondary", color: palette.accentSecondary),
            RoleColor(
                role: "globalCanvasSubtitleAccent",
                color: palette.globalCanvasSubtitleAccent
            ),
            RoleColor(
                role: "globalCanvasClipAccent",
                color: palette.globalCanvasClipAccent
            ),
            RoleColor(
                role: "globalCanvasSilenceAccent",
                color: palette.globalCanvasSilenceAccent
            ),
            RoleColor(role: "accentWarning", color: palette.accentWarning),
            RoleColor(
                role: "recognizedVoiceInputTextAccent",
                color: palette.recognizedVoiceInputTextAccent
            ),
            RoleColor(role: "infoAccentColor", color: palette.infoAccentColor),
            RoleColor(role: "clipEmphasisAccent", color: palette.clipEmphasisAccent),
            RoleColor(role: "accentAlert", color: palette.accentAlert),
            RoleColor(role: "destructiveAccent", color: palette.destructiveAccent),
            RoleColor(role: "menuSelectionAccent", color: palette.menuSelectionAccent),
            RoleColor(role: "timingEditAccent", color: palette.timingEditAccent),
            RoleColor(role: "playheadRestingAccent", color: palette.playheadRestingAccent),
            RoleColor(role: "playheadMovingAccent", color: palette.playheadMovingAccent),
            RoleColor(role: "playheadTailAccent", color: palette.playheadTailAccent),
            RoleColor(role: "playheadFrontKnobAccent", color: palette.playheadFrontKnobAccent),
            RoleColor(role: "playheadRearKnobAccent", color: palette.playheadRearKnobAccent),
            RoleColor(role: "playbackPlayAccent", color: palette.playbackPlayAccent),
            RoleColor(role: "playbackStopAccent", color: palette.playbackStopAccent),
            RoleColor(role: "playbackPlayInk", color: palette.playbackPlayInk),
            RoleColor(role: "playbackStopInk", color: palette.playbackStopInk),
            RoleColor(role: "waveformBlueAccent", color: palette.waveformBlueAccent),
            RoleColor(role: "waveformAccent", color: palette.waveformAccent),
            RoleColor(role: "inactiveWaveformAccent", color: palette.inactiveWaveformAccent),
            RoleColor(
                role: "inactiveClipWaveformSurface",
                color: palette.inactiveClipWaveformSurface
            ),
            RoleColor(role: "accentOnPrimary", color: palette.accentOnPrimary),
            RoleColor(role: "accentPrimarySoftFill", color: palette.accentPrimarySoftFill),
            RoleColor(
                role: "selectedSubtitleSegmentFill",
                color: palette.selectedSubtitleSegmentFill
            ),
            RoleColor(
                role: "selectedSubtitleSegmentStroke",
                color: palette.selectedSubtitleSegmentStroke
            ),
            RoleColor(role: "selectedGapFill", color: palette.selectedGapFill),
            RoleColor(
                role: "subtitleEditorSelectionFill",
                color: palette.subtitleEditorSelectionFill
            ),
            RoleColor(
                role: "subtitleEditorSelectionStroke",
                color: palette.subtitleEditorSelectionStroke
            ),
            RoleColor(
                role: "subtitleEditorSilenceAddActive",
                color: palette.subtitleEditorSilenceAddActive
            ),
            RoleColor(
                role: "subtitleEditorSilenceAddInactive",
                color: palette.subtitleEditorSilenceAddInactive
            ),
            RoleColor(role: "timelineSilenceAddAccent", color: palette.timelineSilenceAddAccent),
            RoleColor(
                role: "timelineSilenceAddInactiveAccent",
                color: palette.timelineSilenceAddInactiveAccent
            ),
            RoleColor(role: "timelineFitDurationAccent", color: palette.timelineFitDurationAccent),
            RoleColor(role: "accentPrimaryStrongFill", color: palette.accentPrimaryStrongFill),
            RoleColor(role: "accentPrimaryBorder", color: palette.accentPrimaryBorder),
            RoleColor(role: "accentPrimaryStroke", color: palette.accentPrimaryStroke),
            RoleColor(role: "selectedGapStroke", color: palette.selectedGapStroke),
            RoleColor(role: "accentPrimaryOutline", color: palette.accentPrimaryOutline),
            RoleColor(role: "accentTrackpadTouchFill", color: palette.accentTrackpadTouchFill),
            RoleColor(role: "accentTrackpadTouchStroke", color: palette.accentTrackpadTouchStroke),
            RoleColor(role: "touchWidgetBase", color: palette.touchWidgetBase),
            RoleColor(role: "bottomMenuBackground", color: palette.bottomMenuBackground),
            RoleColor(role: "controlIslandBackground", color: palette.controlIslandBackground),
            RoleColor(role: "controlIslandPrimaryText", color: palette.controlIslandPrimaryText),
            RoleColor(role: "controlIslandMutedText", color: palette.controlIslandMutedText),
            RoleColor(role: "controlIslandDivider", color: palette.controlIslandDivider),
            RoleColor(role: "controlIslandSubtleFill", color: palette.controlIslandSubtleFill),
            RoleColor(role: "controlIslandSubtleStroke", color: palette.controlIslandSubtleStroke),
            RoleColor(role: "controlIslandSelectedFill", color: palette.controlIslandSelectedFill),
            RoleColor(role: "controlAccentA", color: palette.controlAccentA),
            RoleColor(role: "controlAccentB", color: palette.controlAccentB),
            RoleColor(role: "layoutCornerHandleStroke", color: palette.layoutCornerHandleStroke),
            RoleColor(role: "touchWidgetBorder", color: palette.touchWidgetBorder),
            RoleColor(role: "trackpadDot", color: palette.trackpadDot),
            RoleColor(role: "rowAlternateFill", color: palette.rowAlternateFill),
            RoleColor(role: "rowSelectionFill", color: palette.rowSelectionFill),
            RoleColor(role: "rowBaseText", color: palette.rowBaseText),
            RoleColor(role: "gapStroke", color: palette.gapStroke),
            RoleColor(role: "inactiveSegmentFill", color: palette.inactiveSegmentFill),
            RoleColor(role: "inactiveSegmentStroke", color: palette.inactiveSegmentStroke),
            RoleColor(role: "subtleControlFill", color: palette.subtleControlFill),
            RoleColor(role: "subtleControlStroke", color: palette.subtleControlStroke),
            RoleColor(role: "badgeBackground", color: palette.badgeBackground),
            RoleColor(role: "badgeShadow", color: palette.badgeShadow),
            RoleColor(role: "cardBackground", color: palette.cardBackground),
            RoleColor(role: "cardBorder", color: palette.cardBorder),
            RoleColor(role: "decorativeDivider", color: palette.decorativeDivider),
            RoleColor(role: "selectedControlFill", color: palette.selectedControlFill),
            RoleColor(role: "boundaryArrowFill", color: palette.boundaryArrowFill),
            RoleColor(role: "boundaryArrowIdleFill", color: palette.boundaryArrowIdleFill),
            RoleColor(role: "boundaryArrowStroke", color: palette.boundaryArrowStroke),
            RoleColor(role: "subtitleEditorCloseAccent", color: palette.subtitleEditorCloseAccent),
            RoleColor(role: "videoCanvasCloseAccent", color: palette.videoCanvasCloseAccent),
            RoleColor(role: "markerInformationAccent", color: palette.markerInformationAccent),
            RoleColor(role: "markerUnannotatedAccent", color: palette.markerUnannotatedAccent),
            RoleColor(role: "markerChapterAccent", color: palette.markerChapterAccent),
            RoleColor(role: "markerMemoAccent", color: palette.markerMemoAccent),
            RoleColor(
                role: "markerChapterAndMemoAccent",
                color: palette.markerChapterAndMemoAccent
            ),
            RoleColor(
                role: "warningPreviewDimmedBackground",
                color: palette.warningPreviewDimmedBackground
            ),
            RoleColor(role: "floatingCardShadow", color: palette.floatingCardShadow),
            RoleColor(role: "chromeChipActiveSurface", color: palette.chromeChipActiveSurface),
            RoleColor(role: "boundaryArrowFill", color: palette.boundaryArrowFill),
            RoleColor(role: "boundaryArrowStroke", color: palette.boundaryArrowStroke),
            RoleColor(
                role: "speakerSlotUnassignedChrome",
                color: palette.speakerSlotUnassignedChrome
            ),
            RoleColor(
                role: "speakerSlotUnassignedGlyph",
                color: palette.speakerSlotUnassignedGlyph
            ),
            RoleColor(role: "speakerSlotUnmappedChrome", color: palette.speakerSlotUnmappedChrome)
        ]
    }

    // MARK: Frequency and ranking

    /// Distinct opaque colors of `palette`, ranked ascending by how many roles
    /// use them, ties broken by first declaration index. Pure function of the
    /// role table.
    static func rankedCandidates(of palette: EditorChromePalette) -> [Candidate] {
        let roles = roleColors(of: palette)
        var usage: [Components: Int] = [:]
        var firstAppearance: [Components: (role: String, color: Color, index: Int)] = [:]

        for (index, role) in roles.enumerated() {
            let key = components(role.color)
            usage[key, default: 0] += 1
            if firstAppearance[key] == nil {
                firstAppearance[key] = (role.role, role.color, index)
            }
        }

        return firstAppearance
            .compactMap { key, first -> Candidate? in
                guard key.isOpaque else { return nil }
                return Candidate(
                    role: first.role,
                    color: first.color,
                    components: key,
                    usageCount: usage[key] ?? 0,
                    declarationIndex: first.index
                )
            }
            .sorted { lhs, rhs in
                lhs.usageCount == rhs.usageCount
                    ? lhs.declarationIndex < rhs.declarationIndex
                    : lhs.usageCount < rhs.usageCount
            }
    }

    /// Walks a ranking and returns the first qualifying pair, or the supplied
    /// accent pair. Pure function of its arguments — the fallback branch is
    /// reachable in tests without inventing a broken theme.
    static func select(
        from ranked: [Candidate],
        on surface: Color,
        fallback: (normal: Color, edit: Color),
        source: SelectionSource = .frequency
    ) -> Selection {
        let surfaceComponents = components(surface)
        var chosen: [(candidate: Candidate, contrast: Double)] = []

        for candidate in ranked {
            let contrast = contrastRatio(of: candidate.components, on: surfaceComponents)
            guard contrast >= graphicContrastMinimum else { continue }
            if let first = chosen.first {
                let distance = channelDistance(first.candidate.components, candidate.components)
                guard distance >= minimumInkChannelDistance else { continue }
            }
            chosen.append((candidate, contrast))
            if chosen.count == 2 { break }
        }

        guard chosen.count == 2 else {
            let normal = components(fallback.normal)
            let edit = components(fallback.edit)
            return Selection(
                normalInk: fallback.normal,
                editInk: fallback.edit,
                normalRole: "accentPrimary",
                editRole: "accentSecondary",
                normalHex: normal.hexString,
                editHex: edit.hexString,
                normalUsageCount: 0,
                editUsageCount: 0,
                normalContrast: contrastRatio(of: normal, on: surfaceComponents),
                editContrast: contrastRatio(of: edit, on: surfaceComponents),
                inkChannelDistance: channelDistance(normal, edit),
                usedFallback: true,
                source: source
            )
        }

        return Selection(
            normalInk: chosen[0].candidate.color,
            editInk: chosen[1].candidate.color,
            normalRole: chosen[0].candidate.role,
            editRole: chosen[1].candidate.role,
            normalHex: chosen[0].candidate.components.hexString,
            editHex: chosen[1].candidate.components.hexString,
            normalUsageCount: chosen[0].candidate.usageCount,
            editUsageCount: chosen[1].candidate.usageCount,
            normalContrast: chosen[0].contrast,
            editContrast: chosen[1].contrast,
            inkChannelDistance: channelDistance(
                chosen[0].candidate.components,
                chosen[1].candidate.components
            ),
            usedFallback: false,
            source: source
        )
    }

    // MARK: Dominant tone and its complement

    /// Rule 2. `nil` when the surfaces carry no agreed tint, which is the
    /// owner's own precondition — "전체가 파랑 톤이면" — not a failure.
    static func dominantToneHue(of palette: EditorChromePalette) -> Double? {
        var byName: [String: Color] = [:]
        for role in roleColors(of: palette) where byName[role.role] == nil {
            byName[role.role] = role.color
        }

        var x = 0.0
        var y = 0.0
        var roleCount = 0
        for name in toneSurfaceRoleNames {
            guard let color = byName[name] else { continue }
            let quantized = components(color)
            guard quantized.isOpaque else { continue }
            roleCount += 1
            let weight = chroma(quantized)
            guard weight > 0, let hue = hueDegrees(quantized) else { continue }
            let radians = hue * .pi / 180
            x += weight * cos(radians)
            y += weight * sin(radians)
        }

        guard roleCount > 0 else { return nil }
        let strength = (x * x + y * y).squareRoot() / Double(roleCount)
        guard strength >= minimumDominantToneStrength else { return nil }

        var hue = atan2(y, x) * 180 / .pi
        if hue < 0 { hue += 360 }
        return hue
    }

    /// Rule 3. The complement, pulled back into the warm arc for the two
    /// eye-strain themes whose contract forbids the blue half outright.
    static func complementTargetHue(
        forDominant dominant: Double,
        theme: EditorAccentTheme
    ) -> Double {
        let opposite = (dominant + 180).truncatingRemainder(dividingBy: 360)
        guard LowBlueChromeContract.themes.contains(theme) else { return opposite }
        // The arc is 0...90. Anything outside it snaps to the nearer end, which
        // for an amber-toned theme is 90 — the greenest tone the contract still
        // allows, and therefore the most complementary one available.
        if opposite <= 90 { return opposite }
        return hueDistanceDegrees(opposite, 90) <= hueDistanceDegrees(opposite, 0) ? 90 : 0
    }

    /// Rule 4's synthesis half: one hue, the theme's own saturation, two values
    /// off a fixed ladder. `nil` when the ladder cannot satisfy both gates, or
    /// when a low-blue theme would be handed a color its contract rejects.
    static func synthesizeComplementaryPair(
        hueDegrees targetHue: Double,
        palette: EditorChromePalette,
        theme: EditorAccentTheme,
        on surface: Color
    ) -> Selection? {
        let surfaceComponents = components(surface)
        let isLowBlue = LowBlueChromeContract.themes.contains(theme)

        // Saturation descends only as far as the gates require. A fully
        // saturated blue cannot clear 3:1 on a dark pill at any brightness —
        // blue carries 7% of luminance — which is why `auroraContrast` produced
        // no pair at all at its own saturation. Desaturating toward the pastel
        // of the SAME hue buys luminance without changing the hue the owner
        // asked for, so the most chromatic ink that clears the bar wins.
        // Two stages, most demanding first. Maximizing chroma alone parks the
        // resting ink on the 3:1 floor (measured 3.00, 3.20, 3.27, 3.28); the
        // floor is what the contract forbids going below, not what the pencil
        // should aim at. So a comfortable target is tried across the whole
        // saturation ladder first, and the contract minimum is only accepted
        // when no saturation of this hue can do better.
        for contrastTarget in [syntheticPreferredContrast, graphicContrastMinimum] {
            var saturation = meanChromaticSaturation(of: palette)
            while saturation >= minimumInkChroma {
                var qualifying: [Components] = []
                for value in syntheticValueLadder {
                    let candidate = components(
                        hue: targetHue,
                        saturation: saturation,
                        value: value
                    )
                    guard chroma(candidate) >= minimumInkChroma,
                          contrastRatio(of: candidate, on: surfaceComponents) >= contrastTarget
                    else { continue }
                    if isLowBlue {
                        guard LowBlueChromeContract.satisfies(
                            red: Double(candidate.red) / 255,
                            green: Double(candidate.green) / 255,
                            blue: Double(candidate.blue) / 255
                        ) else { continue }
                    }
                    qualifying.append(candidate)
                }

                // Most COLORFUL first, among those already past the bar.
                // Ordering by contrast instead drove every light theme to a
                // near-black navy (#071B33, #120B33, #141A33 …): technically
                // the complement, visually just dark. Past the bar, the owner
                // asked for a color.
                qualifying.sort {
                    let lhs = chroma($0)
                    let rhs = chroma($1)
                    if lhs != rhs { return lhs > rhs }
                    return contrastRatio(of: $0, on: surfaceComponents)
                        > contrastRatio(of: $1, on: surfaceComponents)
                }

                if let first = qualifying.first,
                   let second = qualifying.first(where: {
                       channelDistance(first, $0) >= minimumInkChannelDistance
                   }) {
                    // The resting pencil is on screen far more than the editing
                    // one, so the more legible of the two takes normal mode.
                    let firstContrast = contrastRatio(of: first, on: surfaceComponents)
                    let secondContrast = contrastRatio(of: second, on: surfaceComponents)
                    return synthesizedSelection(
                        normal: firstContrast >= secondContrast ? first : second,
                        edit: firstContrast >= secondContrast ? second : first,
                        on: surfaceComponents
                    )
                }
                saturation -= 0.05
            }
        }
        return nil
    }

    private static func synthesizedSelection(
        normal: Components,
        edit: Components,
        on surfaceComponents: Components
    ) -> Selection {
        Selection(
            normalInk: color(of: normal),
            editInk: color(of: edit),
            normalRole: "complementarySynthetic",
            editRole: "complementarySynthetic",
            normalHex: normal.hexString,
            editHex: edit.hexString,
            normalUsageCount: 0,
            editUsageCount: 0,
            normalContrast: contrastRatio(of: normal, on: surfaceComponents),
            editContrast: contrastRatio(of: edit, on: surfaceComponents),
            inkChannelDistance: channelDistance(normal, edit),
            usedFallback: false,
            source: .complementarySynthetic
        )
    }

    static func computeSelection(for theme: EditorAccentTheme) -> Selection {
        // `whiteModeEnabled == prefersLightAppearance` (EditorInterfaceSettings),
        // so a theme resolves to exactly one palette and therefore one pair.
        let palette = EditorChromePalette(
            isWhiteModeEnabled: theme.prefersLightAppearance,
            accentTheme: theme
        )
        // The pencil sits inside the transport pill, whose fill is this token
        // (`FooterVideoTransportControlsView`'s rounded background).
        let surface = palette.controlIslandBackground
        let fallback = (normal: palette.accentPrimary, edit: palette.accentSecondary)
        let ranked = rankedCandidates(of: palette)

        // Rule 5 outright: nothing to complement.
        guard let dominant = dominantToneHue(of: palette) else {
            return select(from: ranked, on: surface, fallback: fallback, source: .frequency)
        }
        let target = complementTargetHue(forDominant: dominant, theme: theme)

        // A color is reserved if ANY role that lands on it is reserved — the
        // candidate only remembers the first role that did.
        var reservedColors: Set<Components> = []
        for role in roleColors(of: palette) where reservedSignalRoleNames.contains(role.role) {
            reservedColors.insert(components(role.color))
        }

        // Rule 4, palette half: re-rank the SAME candidates by how close they
        // sit to the complement instead of by how rarely they are used.
        let nearComplement = ranked
            .compactMap { candidate -> (candidate: Candidate, gap: Double)? in
                guard !reservedColors.contains(candidate.components),
                      chroma(candidate.components) >= minimumInkChroma,
                      let hue = hueDegrees(candidate.components) else { return nil }
                let gap = hueDistanceDegrees(hue, target)
                guard gap <= complementaryToleranceDegrees else { return nil }
                if LowBlueChromeContract.themes.contains(theme) {
                    guard LowBlueChromeContract.satisfies(
                        red: Double(candidate.components.red) / 255,
                        green: Double(candidate.components.green) / 255,
                        blue: Double(candidate.components.blue) / 255
                    ) else { return nil }
                }
                return (candidate, gap)
            }
            // The 08-05 instruction narrows the BAND; the 08-04 instruction
            // still orders what is inside it. Ranking by hue distance alone
            // measurably picked `waveformBlueAccent` and `popupBorder` (nine
            // roles) — a pencil that reads as the waveform or as a popup edge
            // is the same failure in a new hue. Rarity first, then closeness to
            // the complement, then declaration order.
            .sorted { lhs, rhs in
                if lhs.candidate.usageCount != rhs.candidate.usageCount {
                    return lhs.candidate.usageCount < rhs.candidate.usageCount
                }
                if lhs.gap != rhs.gap { return lhs.gap < rhs.gap }
                return lhs.candidate.declarationIndex < rhs.candidate.declarationIndex
            }
            .map(\.candidate)

        let picked = select(
            from: nearComplement,
            on: surface,
            fallback: fallback,
            source: .complementaryPalette
        )
        if !picked.usedFallback { return picked }

        // Rule 4, synthesis half.
        if let synthesized = synthesizeComplementaryPair(
            hueDegrees: target,
            palette: palette,
            theme: theme,
            on: surface
        ) {
            return synthesized
        }

        // Rule 5.
        return select(from: ranked, on: surface, fallback: fallback, source: .frequency)
    }

    /// Built once for every theme on first read; `static let` gives the
    /// one-time, thread-safe initialization this needs.
    static let selectionByTheme: [EditorAccentTheme: Selection] = {
        var table: [EditorAccentTheme: Selection] = [:]
        for theme in EditorAccentTheme.allCases {
            table[theme] = computeSelection(for: theme)
        }
        return table
    }()

    static func selection(for theme: EditorAccentTheme) -> Selection {
        selectionByTheme[theme] ?? computeSelection(for: theme)
    }

    // MARK: Color math

    static func components(_ color: Color) -> Components {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return Components(
            red: quantize(Double(red), scale: 255),
            green: quantize(Double(green), scale: 255),
            blue: quantize(Double(blue), scale: 255),
            alpha: quantize(Double(alpha), scale: 1000)
        )
    }

    static func channelDistance(_ lhs: Components, _ rhs: Components) -> Int {
        EditorThemeColorMath.channelDistance(lhs, rhs)
    }

    static func color(of components: Components) -> Color {
        Color(
            red: Double(components.red) / 255,
            green: Double(components.green) / 255,
            blue: Double(components.blue) / 255
        )
    }

    /// `max - min`, normalized. Zero for any grey.
    static func chroma(_ components: Components) -> Double {
        EditorThemeColorMath.chroma(components)
    }

    /// HSV saturation. Zero for black as well as for grey.
    static func saturation(_ components: Components) -> Double {
        EditorThemeColorMath.saturation(components)
    }

    /// Hue in degrees, or `nil` for a grey — which genuinely has none.
    static func hueDegrees(_ components: Components) -> Double? {
        EditorThemeColorMath.hueDegrees(components)
    }

    /// Shortest arc between two hues, 0...180.
    static func hueDistanceDegrees(_ lhs: Double, _ rhs: Double) -> Double {
        EditorThemeColorMath.hueDistanceDegrees(lhs, rhs)
    }

    /// How saturated this theme's genuinely colored roles are, so a synthesized
    /// complement matches the palette's own vividness instead of a constant.
    static func meanChromaticSaturation(of palette: EditorChromePalette) -> Double {
        var total = 0.0
        var count = 0
        for role in roleColors(of: palette) {
            let quantized = components(role.color)
            guard quantized.isOpaque, chroma(quantized) >= minimumInkChroma else { continue }
            total += saturation(quantized)
            count += 1
        }
        guard count > 0 else { return syntheticSaturationRange.lowerBound }
        let mean = total / Double(count)
        return min(max(mean, syntheticSaturationRange.lowerBound), syntheticSaturationRange.upperBound)
    }

    /// HSV -> quantized sRGB, the inverse of `hueDegrees`/`saturation`.
    static func components(hue: Double, saturation: Double, value: Double) -> Components {
        EditorThemeColorMath.color(hue: hue, saturation: saturation, value: value)
    }

    /// WCAG 2.1 contrast, rounded to two decimals so the pinned table is exact.
    static func contrastRatio(of foreground: Components, on background: Components) -> Double {
        EditorThemeColorMath.contrastRatio(of: foreground, on: background)
    }

    static func composite(_ foreground: Components, over background: Components) -> Components {
        EditorThemeColorMath.composite(foreground, over: background)
    }

    static func relativeLuminance(_ components: Components) -> Double {
        EditorThemeColorMath.relativeLuminance(components)
    }

    private static func quantize(_ value: Double, scale: Double) -> Int {
        EditorThemeColorMath.quantize(value, scale: scale)
    }
}

/// Owner 10-step items 7+8: "테마 바꿨는데 연필 색이 왜 저래" was previously
/// unanswerable from the log — `editor_settings_updated` records the requested
/// theme, but not which catalog A/B colors actually resolved for it. This is
/// the resolution, emitted once at apply time.
///
/// Bounded by dedupe: the writer keeps the last reported `(theme, white mode)`
/// pair and drops every repeat, so the `editorInterfaceSettings` publisher —
/// which fires for every unrelated setting too — cannot produce a second row.
/// Catalog lookup and contrast measurement run only on an actual change.
nonisolated final class EditorThemeInkDiagnostics: @unchecked Sendable {
    static let shared = EditorThemeInkDiagnostics()
    static let eventName = "editor_theme_ink_resolved"
    /// Fail-safe cap: even if the dedupe regressed, a settings publisher could
    /// not turn this into per-frame logging.
    static let sessionRecordCap = 500

    private let lock = NSLock()
    private var lastReportedKey: String?
    private var emittedCount = 0

    init() {}

    var loggedRecordCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return min(emittedCount, Self.sessionRecordCap)
    }

    static func fields(
        theme: EditorAccentTheme,
        whiteModeEnabled: Bool
    ) -> [String: AutomationLogValue] {
        let palette = EditorChromePalette(
            isWhiteModeEnabled: theme.prefersLightAppearance,
            accentTheme: theme
        )
        let normal = EditorPencilInkPolicy.components(palette.pencilNormalInk)
        let edit = EditorPencilInkPolicy.components(palette.pencilEditInk)
        let background = EditorPencilInkPolicy.components(
            palette.controlIslandBackground
        )
        let dominantHue = EditorPencilInkPolicy.dominantToneHue(of: palette)
        return [
            "accent_theme": .string(theme.rawValue),
            "white_mode_enabled": .bool(whiteModeEnabled),
            "prefers_light_appearance": .bool(theme.prefersLightAppearance),
            "dominant_hue_present": .bool(dominantHue != nil),
            "dominant_hue_degrees": .double(
                dominantHue.map { ($0 * 100).rounded() / 100 } ?? -1
            ),
            "ink_selection_source": .string("catalog_ab"),
            "normal_ink_hex": .string(normal.hexString),
            "normal_ink_role": .string(EditorThemeColorID.accentB),
            "edit_ink_hex": .string(edit.hexString),
            "edit_ink_role": .string(EditorThemeColorID.accentA),
            "ink_channel_distance": .int(
                EditorPencilInkPolicy.channelDistance(normal, edit)
            ),
            "normal_ink_contrast": .double(
                EditorPencilInkPolicy.contrastRatio(of: normal, on: background)
            ),
            "edit_ink_contrast": .double(
                EditorPencilInkPolicy.contrastRatio(of: edit, on: background)
            ),
            "ink_used_fallback": .bool(false)
        ]
    }

    func recordThemeApplied(theme: EditorAccentTheme, whiteModeEnabled: Bool) {
        let key = "\(theme.rawValue)|\(whiteModeEnabled)"
        lock.lock()
        guard lastReportedKey != key else {
            lock.unlock()
            return
        }
        lastReportedKey = key
        emittedCount += 1
        let isWithinCap = emittedCount <= Self.sessionRecordCap
        lock.unlock()
        guard isWithinCap else { return }
        AutomationLogger.shared.log(
            Self.eventName,
            fields: Self.fields(theme: theme, whiteModeEnabled: whiteModeEnabled)
        )
    }
}
