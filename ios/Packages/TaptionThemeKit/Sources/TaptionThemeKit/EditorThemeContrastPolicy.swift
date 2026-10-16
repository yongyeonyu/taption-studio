import Foundation

/// WCAG 2.2 contrast contract for authored theme leaves (UXD015H-A).
///
/// The table below names every pair whose two colors are both catalog data:
/// a foreground leaf (text ink, icon, stroke, timeline graphic) drawn on a
/// theme surface leaf, optionally through one translucent layer. App-adapter
/// colors that are literals in `EditorChromePalette` (border greys, washes,
/// fixed semantic accents) are audited by the app suite and by
/// `ios/Scripts/audit_theme_contrast.py`, which also mirrors this table.
///
/// Thresholds: SC 1.4.3 text is 4.5:1 unless the role is WCAG "large text".
/// WCAG measures large text in CSS points (18 pt / 14 pt bold = 24 px /
/// 18.67 px); one iOS point renders at one CSS px reference size, so a role is
/// large only at >= 24 pt, or >= 18.67 pt at bold (>= 700) weight. Every text
/// token in `taption-design-tokens.json` is 10-18 pt at <= semibold, so every
/// text requirement currently resolves to 4.5:1. SC 1.4.11 non-text graphics
/// (icons, strokes, tracks, timeline marks) are 3:1. Disabled controls and
/// pure decoration are exempt and are therefore not in this table.
///
/// Bundled themes are corrected in their JSON data (the catalog's convention
/// is to tune shipped HEX values in place behind stable leaf IDs; only the
/// ordered theme-ID list is append-only). Custom palettes keep the user's
/// persisted payload untouched: `contrastViolations(in:)` flags, and
/// `contrastSafeResolvedDefinition(in:id:)` clamps the rendered copy.
public enum EditorThemeContrastPolicy {
    public static let textMinimum = 4.5
    public static let largeTextMinimum = 3.0
    public static let nonTextMinimum = 3.0
    /// Corrections aim this far above a bar. The renderer composites alpha in
    /// floating point, so an 8-bit-exact 3.00 can measure 2.99 on screen
    /// (same reasoning as the 3.1 popup selection-ring target).
    public static let correctionMargin = 0.05

    /// Large-text classification in iOS points (see the type comment).
    public static func isLargeText(pointSize: Double, weight: TaptionDesignFontWeight) -> Bool {
        let isBold = weight == .bold
        return pointSize >= 24 || (isBold && pointSize >= 18.67)
    }

    public static func textMinimum(pointSize: Double, weight: TaptionDesignFontWeight) -> Double {
        isLargeText(pointSize: pointSize, weight: weight) ? largeTextMinimum : textMinimum
    }

    // MARK: Table

    public static let requirements: [EditorThemeContrastRequirement] = {
        var table: [EditorThemeContrastRequirement] = []
        typealias Ink = EditorThemeContrastInk
        typealias Surface = EditorThemeContrastSurface

        func text(
            _ id: String,
            _ role: EditorThemeContrastTextRole,
            _ ink: Ink,
            _ surfaces: [Surface],
            overlay: Ink? = nil,
            scope: EditorThemeContrastScope = .all
        ) {
            for surface in surfaces {
                table.append(.init(
                    id: "\(id)@\(surface.label)", kind: .text, textRole: role,
                    foreground: ink, background: surface, overlay: overlay, scope: scope
                ))
            }
        }

        func graphic(
            _ id: String,
            _ ink: Ink,
            _ surfaces: [Surface],
            overlay: Ink? = nil,
            scope: EditorThemeContrastScope = .all
        ) {
            for surface in surfaces {
                table.append(.init(
                    id: "\(id)@\(surface.label)", kind: .nonText, textRole: nil,
                    foreground: ink, background: surface, overlay: overlay, scope: scope
                ))
            }
        }

        let surface = { (name: String) in Surface.leaf("surface.\(name)") }
        let upperText: [Surface] = [
            surface("app"), surface("panel"), surface("elevated"), surface("toolbar"), .scrollText
        ]
        let primary = Ink.single(EditorThemeColorID.inkPrimary)
        let secondary = Ink.single(EditorThemeColorID.inkSecondary)
        let muted = Ink.single(EditorThemeColorID.inkMuted)

        // SC 1.4.3 text roles.
        text("title.primaryText", .title, primary,
             [surface("app"), surface("panel"), surface("elevated"), surface("topRail")])
        text("section.primaryText", .section, primary,
             [surface("panel"), surface("elevated"), surface("toolbar")])
        text("body.primaryText", .body, primary, upperText)
        text("body.secondaryText", .body, secondary, upperText)
        text("caption.secondaryText", .caption, secondary, [surface("recessed")])
        text("caption.mutedText", .caption, muted, upperText)
        text("placeholder.faintText", .body, muted,
             [surface("elevated"), surface("toolbar"), surface("panel"), .scrollText])
        text("timecode.primaryText", .timecode, primary, [surface("recessed"), surface("toolbar")])
        text("timecode.controlIslandPrimaryText", .timecode, primary, [.controlIsland], scope: .solidOnly)
        text("caption.controlIslandMutedText", .caption, muted, [.controlIsland], scope: .solidOnly)
        text("button.primaryText", .button, primary, [surface("toolbar")])
        text("link.accentPrimary", .body, .upper(EditorThemeColorID.accentA),
             [surface("panel"), surface("elevated"), surface("app")])
        text("link.infoAccent", .body, .upper(EditorThemeColorID.accentB),
             [surface("panel"), surface("elevated"), surface("app")])
        for state in [
            EditorThemeColorID.stateDestructive,
            EditorThemeColorID.stateWarning,
            EditorThemeColorID.stateAlert
        ] {
            text("status.\(state)", .caption, .upper(state), [surface("panel"), surface("elevated")])
        }
        for queue in [
            EditorThemeColorID.stateQueueFilenameCompleted,
            EditorThemeColorID.stateQueueFilenameFailed,
            EditorThemeColorID.stateQueueFilenameNoSpeech
        ] {
            text("status.\(queue)", .caption, .control(queue), [.controlIsland])
        }
        text("selected.subtitleEditorRowText", .body, primary, [surface("panel")],
             overlay: .upper(EditorThemeColorID.subtitleEditorSelectionFill, lightOpacity: 0.26, darkOpacity: 0.24))
        text("selected.badgeText", .caption, primary, [surface("toolbar")])

        // SC 1.4.11 non-text graphics.
        let accent = Ink.upper(EditorThemeColorID.accentA)
        graphic("slider.filledTrack", accent, [surface("elevated"), surface("panel")])
        graphic("toggle.onTrack", accent, [surface("elevated"), surface("panel")])
        graphic("toggle.offThumb", primary, [surface("toolbar"), surface("elevated")])
        graphic("selection.accentPrimaryStroke", accent,
                [surface("panel"), surface("elevated"), surface("app")])
        graphic("selection.subtitleEditorStroke",
                .upper(EditorThemeColorID.subtitleEditorSelectionStroke), [surface("panel")])
        graphic("selection.trackpadTouchStroke",
                .control(EditorThemeColorID.accentA, opacity: 0.98), [surface("touchWidget")], scope: .splitOnly)
        graphic("icon.bottomMenuSelected", .control(EditorThemeColorID.accentA), [.bottomMenu], scope: .splitOnly)
        graphic("icon.bottomMenuProgress", .control(EditorThemeColorID.accentB), [.bottomMenu], scope: .splitOnly)
        graphic("icon.bottomMenuError", .control(EditorThemeColorID.stateDestructive), [.bottomMenu], scope: .splitOnly)
        for item in [
            EditorThemeColorID.timelineJumpInk, EditorThemeColorID.timelineStepInk,
            EditorThemeColorID.timelineSliceClipInk, EditorThemeColorID.timelineSliceSubtitleInk,
            EditorThemeColorID.timelineEraseClipInk, EditorThemeColorID.timelineEraseSubtitleInk,
            EditorThemeColorID.timelineAlignHereInk, EditorThemeColorID.timelineEditInactive,
            EditorThemeColorID.timelineEditActive, EditorThemeColorID.timelinePlayFill,
            EditorThemeColorID.timelinePauseFill, EditorThemeColorID.timelineFitDuration
        ] {
            graphic("icon.\(item)", .control(item), [.controlIsland])
        }
        graphic("icon.\(EditorThemeColorID.timelinePlayInk)", .control(EditorThemeColorID.timelinePlayInk),
                [.controlLeaf(EditorThemeColorID.timelinePlayFill)])
        graphic("icon.\(EditorThemeColorID.timelinePauseInk)", .control(EditorThemeColorID.timelinePauseInk),
                [.controlLeaf(EditorThemeColorID.timelinePauseFill)])
        graphic("icon.\(EditorThemeColorID.subtitleEditorClose)",
                .upper(EditorThemeColorID.subtitleEditorClose), [surface("panel"), surface("elevated")])
        for item in [
            EditorThemeColorID.subtitleEditorSilenceAddActive,
            EditorThemeColorID.subtitleEditorSilenceAddInactive
        ] {
            graphic("icon.\(item)", .upper(item), [surface("panel")],
                    overlay: .single(EditorThemeColorID.surfaceElevated, opacity: 0.92))
        }
        for item in [EditorThemeColorID.timelineSilenceAdd, EditorThemeColorID.timelineSilenceAddInactive] {
            graphic("icon.\(item)", .upper(item, opacity: 0.92), [surface("app"), surface("recessed")])
        }
        graphic("icon.\(EditorThemeColorID.stateProjectGroupIcon)",
                .upper(EditorThemeColorID.stateProjectGroupIcon), [surface("elevated")])
        for item in [
            EditorThemeColorID.timelineWaveform,
            EditorThemeColorID.playheadTail, EditorThemeColorID.playheadFrontKnob,
            EditorThemeColorID.playheadRearKnob,
            EditorThemeColorID.boundaryArrowIdle, EditorThemeColorID.boundaryArrowSelected,
            EditorThemeColorID.boundaryDiamondIdle, EditorThemeColorID.boundaryDiamondSelected,
            EditorThemeColorID.boundaryMergePreview, EditorThemeColorID.boundaryMoving,
            EditorThemeColorID.boundaryError
        ] {
            graphic("graphic.\(item)", .upper(item), [surface("app"), surface("recessed")])
        }
        for item in [
            EditorThemeColorID.globalCanvasClipSegment,
            EditorThemeColorID.globalCanvasSubtitleSegment,
            EditorThemeColorID.globalCanvasSilenceSegment
        ] {
            graphic("graphic.\(item)", .globalCanvas(item), [.leaf(EditorThemeColorID.globalCanvasBackground)])
        }
        return table
    }()

    // MARK: Audit

    public static func violations(
        in definition: EditorThemePaletteDefinition
    ) -> [EditorThemeContrastViolation] {
        let context = EditorThemeContrastContext(definition: definition)
        return requirements.compactMap { requirement in
            guard requirement.scope.applies(to: context),
                  let measured = measure(requirement, in: definition, context: context),
                  measured.ratio < requirement.minimumRatio else { return nil }
            return EditorThemeContrastViolation(
                requirementID: requirement.id,
                foregroundColorID: measured.foregroundID,
                foregroundHex: measured.foreground.hexString,
                backgroundHex: measured.background.hexString,
                ratio: measured.ratio,
                minimum: requirement.minimumRatio
            )
        }
    }

    /// Returns the definition with every failing foreground leaf moved by the
    /// smallest OKLCH lightness step that clears all of that leaf's
    /// requirements. Hue is preserved; chroma only drops where the lighter or
    /// darker color would leave the sRGB gamut. Surfaces are never changed.
    public static func correcting(
        _ definition: EditorThemePaletteDefinition
    ) -> EditorThemePaletteDefinition {
        var colors = definition.colors
        // A corrected fill (play/pause) can become the background of its own
        // ink, so a second pass re-measures with the new fill.
        for _ in 0..<3 {
            guard let current = try? EditorThemePaletteDefinition(
                id: definition.id,
                appearanceFamily: definition.appearanceFamily,
                splitArrangement: definition.splitArrangement,
                colors: colors
            ) else { return definition }
            let failing = Set(violations(in: current).map(\.foregroundColorID))
            guard !failing.isEmpty else { return current }
            let context = EditorThemeContrastContext(definition: current)
            for leaf in failing.sorted() {
                var constraints: [(EditorThemeColorMath.QuantizedColor, Int, Double)] = []
                for requirement in requirements where requirement.scope.applies(to: context) {
                    guard let measured = measure(requirement, in: current, context: context),
                          measured.foregroundID == leaf else { continue }
                    constraints.append((measured.background, measured.foregroundAlpha, requirement.minimumRatio))
                }
                guard let original = quantized(current.colors[leaf]) else { continue }
                colors[leaf] = EditorThemeOKLCH.correctLightness(
                    of: original,
                    satisfying: constraints
                ).hexString
            }
        }
        return (try? EditorThemePaletteDefinition(
            id: definition.id,
            appearanceFamily: definition.appearanceFamily,
            splitArrangement: definition.splitArrangement,
            colors: colors
        )) ?? definition
    }

    /// Smallest opacity (in hundredths, never below `authoredOpacity`) at which
    /// an opaque ink clears `minimumRatio` over `background`. Used by app
    /// adapters whose literal washes must adapt to a theme's actual surface.
    public static func minimumOpacity(
        of ink: EditorThemeColorMath.QuantizedColor,
        over background: EditorThemeColorMath.QuantizedColor,
        minimumRatio: Double,
        authoredOpacity: Double
    ) -> Double {
        var hundredths = Int((min(max(authoredOpacity, 0), 1) * 100).rounded())
        while hundredths < 100 {
            let candidate = EditorThemeColorMath.QuantizedColor(
                red: ink.red, green: ink.green, blue: ink.blue, alpha: hundredths * 10
            )
            if EditorThemeColorMath.contrastRatio(of: candidate, on: background)
                >= minimumRatio + correctionMargin {
                return Double(hundredths) / 100
            }
            hundredths += 1
        }
        return 1
    }

    // MARK: Measurement

    struct Measurement {
        let foregroundID: String
        let foreground: EditorThemeColorMath.QuantizedColor
        let foregroundAlpha: Int
        let background: EditorThemeColorMath.QuantizedColor
        let ratio: Double
    }

    static func measure(
        _ requirement: EditorThemeContrastRequirement,
        in definition: EditorThemePaletteDefinition,
        context: EditorThemeContrastContext
    ) -> Measurement? {
        guard let baseID = requirement.background.colorID(in: context),
              var background = quantized(definition.colors[baseID]) else { return nil }
        if let overlay = requirement.overlay {
            let overlayID = overlay.colorID(in: context)
            guard let layer = quantized(definition.colors[overlayID]) else { return nil }
            background = EditorThemeColorMath.composite(
                layer.withAlpha(overlay.alpha(in: context)),
                over: background
            )
        }
        let foregroundID = requirement.foreground.colorID(in: context)
        guard let ink = quantized(definition.colors[foregroundID]) else { return nil }
        let alpha = requirement.foreground.alpha(in: context)
        let foreground = ink.withAlpha(alpha)
        return Measurement(
            foregroundID: foregroundID,
            foreground: foreground.isOpaque
                ? foreground
                : EditorThemeColorMath.composite(foreground, over: background),
            foregroundAlpha: alpha,
            background: background,
            ratio: EditorThemeColorMath.contrastRatio(of: foreground, on: background)
        )
    }

    static func quantized(_ hex: String?) -> EditorThemeColorMath.QuantizedColor? {
        guard let hex, let rgb = try? EditorThemeRGB(hex: hex) else { return nil }
        return .init(red: Int(rgb.red), green: Int(rgb.green), blue: Int(rgb.blue), alpha: 1_000)
    }
}

// MARK: - Table vocabulary

public enum EditorThemeContrastKind: String, Sendable {
    case text
    case nonText
}

/// Text roles with the size/weight of their typography token.
public enum EditorThemeContrastTextRole: String, CaseIterable, Sendable {
    case title, section, body, caption, button, timecode

    public var pointSize: Double {
        let typography = TaptionDesignTokenCatalog.bundled.semantic.typography
        switch self {
        case .title: return typography.screenTitleFontSize
        case .section: return typography.panelTitleFontSize
        case .body: return typography.bodyFontSize
        case .caption: return typography.metadataFontSize
        case .button: return typography.buttonFontSize
        case .timecode: return typography.timecodeFontSize
        }
    }

    public var weight: TaptionDesignFontWeight {
        let typography = TaptionDesignTokenCatalog.bundled.semantic.typography
        switch self {
        case .title, .section, .button: return typography.emphasisWeight
        case .body, .caption, .timecode: return typography.regularWeight
        }
    }

    public var minimumRatio: Double {
        EditorThemeContrastPolicy.textMinimum(pointSize: pointSize, weight: weight)
    }
}

/// Which paired variant a leaf resolves to.
public enum EditorThemeContrastPolarity: Hashable, Sendable {
    /// Upper editor appearance (`isWhiteModeEnabled`).
    case upper
    /// Lower direct-control appearance (`usesLightControlAppearance`).
    case control
    /// The global canvas' own luminance polarity.
    case globalCanvas
}

public struct EditorThemeContrastInk: Hashable, Sendable {
    public let colorID: String
    public let polarity: EditorThemeContrastPolarity?
    public let lightOpacity: Double
    public let darkOpacity: Double

    public static func single(_ id: String, opacity: Double = 1) -> Self {
        .init(colorID: id, polarity: nil, lightOpacity: opacity, darkOpacity: opacity)
    }

    public static func upper(_ id: String, opacity: Double = 1) -> Self {
        .init(colorID: id, polarity: .upper, lightOpacity: opacity, darkOpacity: opacity)
    }

    public static func upper(_ id: String, lightOpacity: Double, darkOpacity: Double) -> Self {
        .init(colorID: id, polarity: .upper, lightOpacity: lightOpacity, darkOpacity: darkOpacity)
    }

    public static func control(_ id: String, opacity: Double = 1) -> Self {
        .init(colorID: id, polarity: .control, lightOpacity: opacity, darkOpacity: opacity)
    }

    public static func globalCanvas(_ id: String) -> Self {
        .init(colorID: id, polarity: .globalCanvas, lightOpacity: 1, darkOpacity: 1)
    }

    func colorID(in context: EditorThemeContrastContext) -> String {
        guard let polarity else { return colorID }
        return "\(colorID).\(context.isLight(polarity) ? "onLight" : "onDark")"
    }

    func alpha(in context: EditorThemeContrastContext) -> Int {
        EditorThemeColorMath.quantize(context.upperIsLight ? lightOpacity : darkOpacity, scale: 1_000)
    }
}

public enum EditorThemeContrastSurface: Hashable, Sendable {
    /// A single-value surface leaf such as `surface.panel`.
    case leaf(String)
    /// A paired leaf resolved on the control polarity (play/pause fills).
    case controlLeaf(String)
    /// `EditorChromePalette.scrollSurface`: light scroll areas use the scroll
    /// (split) or touch-widget (solid) surface; dark ones keep the panel.
    case scrollText
    /// `controlIslandBackground`: touch widget for split, toolbar otherwise.
    case controlIsland
    /// `bottomMenuBackground`: touch widget for split, panel otherwise.
    case bottomMenu

    var label: String {
        switch self {
        case let .leaf(id): return id.replacingOccurrences(of: "surface.", with: "")
        case let .controlLeaf(id): return id
        case .scrollText: return "scrollText"
        case .controlIsland: return "controlIsland"
        case .bottomMenu: return "bottomMenu"
        }
    }

    func colorID(in context: EditorThemeContrastContext) -> String? {
        switch self {
        case let .leaf(id):
            return id
        case let .controlLeaf(id):
            return "\(id).\(context.controlIsLight ? "onLight" : "onDark")"
        case .scrollText:
            guard context.upperIsLight else { return EditorThemeColorID.surfacePanel }
            return context.isSplit ? EditorThemeColorID.surfaceScroll : EditorThemeColorID.surfaceTouchWidget
        case .controlIsland:
            return context.isSplit ? EditorThemeColorID.surfaceTouchWidget : EditorThemeColorID.surfaceToolbar
        case .bottomMenu:
            return context.isSplit ? EditorThemeColorID.surfaceTouchWidget : EditorThemeColorID.surfacePanel
        }
    }
}

public enum EditorThemeContrastScope: Hashable, Sendable {
    case all
    case splitOnly
    case solidOnly

    func applies(to context: EditorThemeContrastContext) -> Bool {
        switch self {
        case .all: return true
        case .splitOnly: return context.isSplit
        case .solidOnly: return !context.isSplit
        }
    }
}

public struct EditorThemeContrastRequirement: Hashable, Sendable {
    public let id: String
    public let kind: EditorThemeContrastKind
    public let textRole: EditorThemeContrastTextRole?
    public let foreground: EditorThemeContrastInk
    public let background: EditorThemeContrastSurface
    public let overlay: EditorThemeContrastInk?
    public let scope: EditorThemeContrastScope

    public var minimumRatio: Double {
        switch kind {
        case .text: return textRole?.minimumRatio ?? EditorThemeContrastPolicy.textMinimum
        case .nonText: return EditorThemeContrastPolicy.nonTextMinimum
        }
    }
}

public struct EditorThemeContrastViolation: Equatable, Sendable {
    public let requirementID: String
    public let foregroundColorID: String
    public let foregroundHex: String
    public let backgroundHex: String
    public let ratio: Double
    public let minimum: Double
}

/// Appearance facts the app adapter derives from a definition.
struct EditorThemeContrastContext {
    let upperIsLight: Bool
    let controlIsLight: Bool
    let isSplit: Bool
    let globalCanvasIsLight: Bool

    init(definition: EditorThemePaletteDefinition) {
        isSplit = definition.appearanceFamily == "split"
        switch definition.splitArrangement {
        case "lightUpperDarkLower": upperIsLight = true
        case "darkUpperLightLower": upperIsLight = false
        default: upperIsLight = definition.appearanceFamily == "light"
        }
        controlIsLight = isSplit
            ? definition.splitArrangement != "lightUpperDarkLower"
            : upperIsLight
        globalCanvasIsLight = (try? EditorThemeRGB(
            hex: definition.colors[EditorThemeColorID.globalCanvasBackground] ?? ""
        ))?.relativeLuminance ?? 0 >= 0.5
    }

    func isLight(_ polarity: EditorThemeContrastPolarity) -> Bool {
        switch polarity {
        case .upper: return upperIsLight
        case .control: return controlIsLight
        case .globalCanvas: return globalCanvasIsLight
        }
    }
}

private extension EditorThemeColorMath.QuantizedColor {
    func withAlpha(_ alpha: Int) -> Self {
        .init(red: red, green: green, blue: blue, alpha: alpha)
    }
}

// MARK: - OKLCH lightness correction

enum EditorThemeOKLCH {
    struct LCH { var lightness: Double; var chroma: Double; var hue: Double }

    static func lch(_ color: EditorThemeColorMath.QuantizedColor) -> LCH {
        func linear(_ value: Int) -> Double {
            let channel = Double(value) / 255
            return channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        let r = linear(color.red), g = linear(color.green), b = linear(color.blue)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        let lightness = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
        let a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
        let bb = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        var hue = atan2(bb, a) * 180 / .pi
        if hue < 0 { hue += 360 }
        return LCH(lightness: lightness, chroma: (a * a + bb * bb).squareRoot(), hue: hue)
    }

    static func linearRGB(_ value: LCH) -> (Double, Double, Double) {
        let a = value.chroma * cos(value.hue * .pi / 180)
        let b = value.chroma * sin(value.hue * .pi / 180)
        let l = pow(value.lightness + 0.3963377774 * a + 0.2158037573 * b, 3)
        let m = pow(value.lightness - 0.1055613458 * a - 0.0638541728 * b, 3)
        let s = pow(value.lightness - 0.0894841775 * a - 1.2914855480 * b, 3)
        return (
            4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
            -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
            -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
        )
    }

    /// In-gamut sRGB: chroma is reduced (lightness and hue kept) until it fits.
    static func color(_ value: LCH) -> EditorThemeColorMath.QuantizedColor {
        func inGamut(_ rgb: (Double, Double, Double)) -> Bool {
            [rgb.0, rgb.1, rgb.2].allSatisfy { $0 >= -1e-9 && $0 <= 1 + 1e-9 }
        }
        var rgb = linearRGB(value)
        if !inGamut(rgb) {
            var low = 0.0, high = value.chroma
            for _ in 0..<40 {
                let mid = (low + high) / 2
                if inGamut(linearRGB(LCH(lightness: value.lightness, chroma: mid, hue: value.hue))) {
                    low = mid
                } else {
                    high = mid
                }
            }
            rgb = linearRGB(LCH(lightness: value.lightness, chroma: low, hue: value.hue))
        }
        func gamma(_ channel: Double) -> Int {
            let clamped = min(max(channel, 0), 1)
            let encoded = clamped <= 0.0031308 ? 12.92 * clamped : 1.055 * pow(clamped, 1 / 2.4) - 0.055
            return EditorThemeColorMath.quantize(encoded, scale: 255)
        }
        return .init(red: gamma(rgb.0), green: gamma(rgb.1), blue: gamma(rgb.2), alpha: 1_000)
    }

    /// Walks OKLCH lightness away from the backgrounds in 0.002 steps and
    /// returns the first color that clears every `(background, alpha, minimum)`
    /// constraint; the opposite direction is tried only when the preferred one
    /// cannot succeed. Mirrors `correct_color` in audit_theme_contrast.py.
    static func correctLightness(
        of original: EditorThemeColorMath.QuantizedColor,
        satisfying constraints: [(EditorThemeColorMath.QuantizedColor, Int, Double)]
    ) -> EditorThemeColorMath.QuantizedColor {
        func passes(_ candidate: EditorThemeColorMath.QuantizedColor) -> Bool {
            constraints.allSatisfy { background, alpha, minimum in
                EditorThemeColorMath.contrastRatio(
                    of: .init(red: candidate.red, green: candidate.green, blue: candidate.blue, alpha: alpha),
                    on: background
                ) >= minimum + EditorThemeContrastPolicy.correctionMargin
            }
        }
        guard !constraints.isEmpty, !passes(original) else { return original }
        let start = lch(original)
        let meanLuminance = constraints.map { EditorThemeColorMath.relativeLuminance($0.0) }
            .reduce(0, +) / Double(constraints.count)
        let preferred: Double = meanLuminance < 0.18 ? 1 : -1
        for direction in [preferred, -preferred] {
            var lightness = start.lightness
            while lightness > 0, lightness < 1 {
                lightness += direction * 0.002
                let candidate = color(LCH(
                    lightness: min(max(lightness, 0), 1), chroma: start.chroma, hue: start.hue
                ))
                if passes(candidate) { return candidate }
            }
        }
        let black = EditorThemeColorMath.QuantizedColor(red: 0, green: 0, blue: 0, alpha: 1_000)
        let white = EditorThemeColorMath.QuantizedColor(red: 255, green: 255, blue: 255, alpha: 1_000)
        func worst(_ candidate: EditorThemeColorMath.QuantizedColor) -> Double {
            constraints.map { EditorThemeColorMath.contrastRatio(of: candidate, on: $0.0) }.min() ?? 0
        }
        return worst(black) >= worst(white) ? black : white
    }
}

// MARK: - Custom palette contrast path

public extension EditorThemeCustomPalette {
    /// Flags every requirement the user's palette fails, without changing the
    /// persisted payload. Empty means the palette renders as authored.
    func contrastViolations(
        in catalog: EditorThemePaletteCatalog = .bundled
    ) throws -> [EditorThemeContrastViolation] {
        EditorThemeContrastPolicy.violations(in: try resolvedDefinition(in: catalog))
    }

    /// Throws `contrastBelowMinimum` for the first failing requirement, in
    /// table order, like the other payload validators.
    func validateContrast(in catalog: EditorThemePaletteCatalog = .bundled) throws {
        guard let first = try contrastViolations(in: catalog).first else { return }
        throw EditorThemeCustomPaletteError.contrastBelowMinimum(
            requirement: first.requirementID,
            colorID: first.foregroundColorID,
            ratio: first.ratio,
            minimum: first.minimum
        )
    }

    /// The rendered copy: the raw resolution with every failing foreground
    /// leaf clamped by `EditorThemeContrastPolicy.correcting(_:)`.
    func contrastSafeResolvedDefinition(
        in catalog: EditorThemePaletteCatalog = .bundled,
        id: String = Self.defaultResolvedThemeID
    ) throws -> EditorThemePaletteDefinition {
        EditorThemeContrastPolicy.correcting(try resolvedDefinition(in: catalog, id: id))
    }
}

public extension EditorThemePaletteCatalog {
    func contrastSafeResolvedPaletteDefinition(
        for customPalette: EditorThemeCustomPalette,
        id: String = EditorThemeCustomPalette.defaultResolvedThemeID
    ) throws -> EditorThemePaletteDefinition {
        try customPalette.contrastSafeResolvedDefinition(in: self, id: id)
    }
}
