import SwiftUI
import Testing
import UIKit
@testable import Taption

/// White mode (`whiteModeEnabled == accentTheme.prefersLightAppearance`) put
/// dark-tuned chrome on light surfaces: the subtitle-row speaker badge was
/// reported invisible, and the audit found 173 under-contrast pairs across the
/// five light themes.
///
/// These tests assert WCAG **contrast ratios**, never literal color values, so
/// the palette stays free to retune as long as it keeps clearing the bar.
/// Thresholds follow WCAG 2.1: 4.5:1 for text (1.4.3), 3:1 for icons, glyphs
/// and control-delimiting strokes (1.4.11). Purely decorative hairlines are
/// exempt from 1.4.11 and only carry a perceptibility floor.
@MainActor
struct EditorChromePaletteWhiteModeContrastTests {
    private static let textMinimum = 4.5
    private static let graphicMinimum = 3.0
    private static let decorativeMinimum = 1.6

    private static var lightThemes: [EditorAccentTheme] {
        EditorAccentTheme.allCases.filter(\.prefersLightAppearance)
    }

    private static var darkThemes: [EditorAccentTheme] {
        EditorAccentTheme.allCases.filter { !$0.prefersLightAppearance }
    }

    private static func palette(_ theme: EditorAccentTheme) -> EditorChromePalette {
        EditorChromePalette(isWhiteModeEnabled: theme.prefersLightAppearance, accentTheme: theme)
    }

    // MARK: - Owner report: the subtitle-editor speaker icon

    @Test func speakerSlotChromeGlyphsClearTheTextBarOnEveryLightPanel() {
        for theme in Self.lightThemes {
            let palette = Self.palette(theme)
            for surface in [palette.panelBackground, palette.appBackground, palette.popupBackground] {
                for slot in SpeakerPresentation.slots {
                    let chrome = SpeakerPalette.color(hex: palette.speakerSlotChromeHex(for: slot.colorHex))
                    let ratio = ContrastMath.ratio(of: chrome, on: surface)
                    #expect(
                        ratio >= Self.textMinimum,
                        "\(theme.rawValue) \(slot.name) badge glyph is \(ratio):1"
                    )
                }

                let unassignedGlyph = ContrastMath.ratio(of: palette.speakerSlotUnassignedGlyph, on: surface)
                #expect(unassignedGlyph >= Self.textMinimum, "\(theme.rawValue) '--' badge glyph is \(unassignedGlyph):1")

                let unmapped = ContrastMath.ratio(of: palette.speakerSlotUnmappedChrome, on: surface)
                #expect(unmapped >= Self.textMinimum, "\(theme.rawValue) imported-speaker badge is \(unmapped):1")
            }
        }
    }

    /// Darkening inside the hue family, not hue rotation: the four slots have
    /// to stay tellable apart in white mode, otherwise a readable badge would
    /// still fail at the job the color exists for.
    @Test func speakerSlotChromeKeepsFourDistinguishableSlotsInWhiteMode() {
        for theme in Self.lightThemes {
            let palette = Self.palette(theme)
            let chromeColors = SpeakerPresentation.slots.map {
                SpeakerPalette.color(hex: palette.speakerSlotChromeHex(for: $0.colorHex))
            }
            for i in chromeColors.indices {
                for j in chromeColors.indices where j > i {
                    let hueGap = ContrastMath.hueDistanceDegrees(chromeColors[i], chromeColors[j])
                    #expect(
                        chromeColors[i] != chromeColors[j],
                        "\(theme.rawValue) collapsed two speaker slots onto one chrome color"
                    )
                    #expect(
                        hueGap >= 25,
                        "\(theme.rawValue) slots \(i + 1)/\(j + 1) are only \(hueGap)deg apart"
                    )
                }
            }
        }
    }

    /// `SpeakerSlot.colorHex` is persisted identity: `SRTSpeakerColorCodec`
    /// writes it into SRT and the subtitle style seeds from it. Chrome may
    /// substitute a readable variant; the stored value may not move, and dark
    /// mode must still render the stored value itself.
    @Test func speakerSlotStoredIdentityIsNeverRewrittenByChrome() {
        for theme in Self.darkThemes {
            let palette = Self.palette(theme)
            for slot in SpeakerPresentation.slots {
                #expect(palette.speakerSlotChromeHex(for: slot.colorHex) == slot.colorHex)
            }
        }

        #expect(SpeakerPresentation.slots.map(\.colorHex) == ["#579DFF", "#75C76B", "#FF9F2F", "#D682FF"])
        for slot in SpeakerPresentation.slots {
            #expect(SpeakerPresentation.speakerID(forColorHex: slot.colorHex) == slot.id)
        }
    }

    @Test func speakerSlotChromeLeavesUnknownColorsAlone() {
        // A custom/imported speaker color is user data with no chrome variant.
        #expect(
            SpeakerSlotChromePalette.chromeHex(for: "#123456", isWhiteModeEnabled: true) == "#123456"
        )
        // Case and '#' normalization still resolve a known slot.
        #expect(
            SpeakerSlotChromePalette.chromeHex(for: "579dff", isWhiteModeEnabled: true) == "#1D4ED8"
        )
    }

    // MARK: - Palette-wide audit

    @Test func whiteModeTextRolesClearTheTextBar() {
        for theme in Self.lightThemes {
            let palette = Self.palette(theme)
            let cases: [(String, Color, [Color])] = [
                ("primaryText", palette.primaryText, [palette.panelBackground, palette.appBackground, palette.popupBackground]),
                ("secondaryText", palette.secondaryText, [palette.panelBackground, palette.popupBackground]),
                ("mutedText", palette.mutedText, [palette.panelBackground, palette.popupBackground]),
                ("faintText", palette.faintText, [palette.panelBackground, palette.appBackground]),
                ("rowBaseText", palette.rowBaseText, [palette.panelBackground, palette.rowAlternateFill]),
                ("recognizedVoiceInputTextAccent", palette.recognizedVoiceInputTextAccent, [palette.panelBackground, palette.appBackground])
            ]
            for (role, color, surfaces) in cases {
                for surface in surfaces {
                    let ratio = ContrastMath.ratio(of: color, on: surface)
                    #expect(ratio >= Self.textMinimum, "\(theme.rawValue).\(role) is \(ratio):1")
                }
            }

            // Label drawn on the filled accent control.
            let filled = ContrastMath.composite(palette.accentPrimaryStrongFill, over: palette.panelBackground)
            let onPrimary = ContrastMath.ratio(of: palette.accentOnPrimary, on: filled)
            #expect(onPrimary >= Self.textMinimum, "\(theme.rawValue).accentOnPrimary is \(onPrimary):1")
        }
    }

    @Test func whiteModeIconGlyphAndStrokeRolesClearTheGraphicBar() {
        for theme in Self.lightThemes {
            let palette = Self.palette(theme)
            let panelAndApp = [palette.panelBackground, palette.appBackground]
            let cases: [(String, Color, [Color])] = [
                ("accentPrimary", palette.accentPrimary, panelAndApp),
                ("accentSecondary", palette.accentSecondary, panelAndApp),
                ("accentWarning", palette.accentWarning, panelAndApp),
                ("accentAlert", palette.accentAlert, panelAndApp),
                ("infoAccentColor", palette.infoAccentColor, panelAndApp),
                ("clipEmphasisAccent", palette.clipEmphasisAccent, panelAndApp),
                ("destructiveAccent", palette.destructiveAccent, panelAndApp),
                ("menuSelectionAccent", palette.menuSelectionAccent, panelAndApp),
                ("timingEditAccent", palette.timingEditAccent, panelAndApp),
                ("playheadRestingAccent", palette.playheadRestingAccent, panelAndApp),
                ("playheadMovingAccent", palette.playheadMovingAccent, panelAndApp),
                ("playbackPlayAccent", palette.playbackPlayAccent, panelAndApp),
                ("playbackStopAccent", palette.playbackStopAccent, panelAndApp),
                ("accentPrimaryStroke", palette.accentPrimaryStroke, panelAndApp),
                ("accentPrimaryStrongFill", palette.accentPrimaryStrongFill, panelAndApp),
                ("selectedGapStroke", palette.selectedGapStroke, panelAndApp),
                ("gapStroke", palette.gapStroke, [palette.appBackground, palette.surfaceRecessed]),
                ("border", palette.border, panelAndApp),
                ("waveformAccent", palette.waveformAccent, [palette.surfaceRecessed, palette.appBackground]),
                ("inactiveWaveformAccent", palette.inactiveWaveformAccent, [palette.surfaceRecessed, palette.appBackground]),
                ("accentTrackpadTouchStroke", palette.accentTrackpadTouchStroke, [palette.surfaceRecessed, palette.panelBackground]),
                ("inactiveSegmentStroke", palette.inactiveSegmentStroke, [palette.inactiveSegmentFill, palette.appBackground]),
                ("subtleControlStroke", palette.subtleControlStroke, [palette.subtleControlFill, palette.panelBackground])
            ]
            for (role, color, surfaces) in cases {
                for surface in surfaces {
                    let ratio = ContrastMath.ratio(of: color, on: surface)
                    #expect(ratio >= Self.graphicMinimum, "\(theme.rawValue).\(role) is \(ratio):1")
                }
            }
        }
    }

    /// Decorative hairlines are exempt from WCAG 1.4.11, but they still have to
    /// be visible at all — before this pass some were under 1.2:1.
    @Test func whiteModeDecorativeHairlinesStayPerceptible() {
        for theme in Self.lightThemes {
            let palette = Self.palette(theme)
            let cases: [(String, Color, [Color])] = [
                ("divider", palette.divider, [palette.panelBackground, palette.appBackground]),
                ("popupBorder", palette.popupBorder, [palette.popupBackground, palette.appBackground]),
                ("accentPrimaryBorder", palette.accentPrimaryBorder, [palette.panelBackground, palette.appBackground]),
                ("accentPrimaryOutline", palette.accentPrimaryOutline, [palette.panelBackground, palette.appBackground]),
                ("touchWidgetBorder", palette.touchWidgetBorder, [palette.touchWidgetBase, palette.appBackground]),
                ("trackpadDot", palette.trackpadDot, [palette.surfaceRecessed])
            ]
            for (role, color, surfaces) in cases {
                for surface in surfaces {
                    let ratio = ContrastMath.ratio(of: color, on: surface)
                    #expect(ratio >= Self.decorativeMinimum, "\(theme.rawValue).\(role) is \(ratio):1")
                }
            }
        }
    }

    /// The retune must be confined to white mode. Dark palettes are the shipped
    /// look and stay byte-identical.
    @Test func darkPalettesAreUntouchedByTheWhiteModeRetune() {
        #expect(
            ContrastMath.hexString(EditorAccentTheme.auroraContrast.clipEmphasis) == "#F59E0B",
            "splitting the arctic/aurora clipEmphasis case must not move the dark aurora amber"
        )

        for theme in Self.darkThemes {
            let palette = Self.palette(theme)
            #expect(!palette.isWhiteModeEnabled)

            let accent = ContrastMath.components(theme.darkAccent)
            let alphaPinned: [(String, Color, Double)] = [
                ("accentPrimaryStroke", palette.accentPrimaryStroke, 0.95),
                ("accentPrimaryStrongFill", palette.accentPrimaryStrongFill, 0.95),
                ("accentPrimaryBorder", palette.accentPrimaryBorder, 0.74),
                ("accentPrimaryOutline", palette.accentPrimaryOutline, 0.18),
                ("accentTrackpadTouchStroke", palette.accentTrackpadTouchStroke, 0.90)
            ]
            for (role, color, alpha) in alphaPinned {
                let c = ContrastMath.components(color)
                #expect(abs(c.alpha - alpha) < 0.005, "\(theme.rawValue).\(role) alpha is \(c.alpha)")
                #expect(abs(c.red - accent.red) < 0.005, "\(theme.rawValue).\(role) hue drifted")
                #expect(abs(c.green - accent.green) < 0.005, "\(theme.rawValue).\(role) hue drifted")
                #expect(abs(c.blue - accent.blue) < 0.005, "\(theme.rawValue).\(role) hue drifted")
            }

            let gapStroke = ContrastMath.components(palette.selectedGapStroke)
            #expect(abs(gapStroke.alpha - 0.98) < 0.005, "\(theme.rawValue).selectedGapStroke alpha is \(gapStroke.alpha)")

            let whiteWashes: [(String, Color, Double)] = [
                ("border", palette.border, 0.16),
                ("divider", palette.divider, 0.14),
                ("touchWidgetBorder", palette.touchWidgetBorder, 0.12),
                ("inactiveSegmentStroke", palette.inactiveSegmentStroke, 0.18),
                ("subtleControlStroke", palette.subtleControlStroke, 0.22),
                ("faintText", palette.faintText, 0.55)
            ]
            for (role, color, alpha) in whiteWashes {
                let c = ContrastMath.components(color)
                #expect(abs(c.alpha - alpha) < 0.005, "\(theme.rawValue).\(role) alpha is \(c.alpha)")
                #expect(min(c.red, c.green, c.blue) > 0.99, "\(theme.rawValue).\(role) is no longer a white wash")
            }

            let dot = ContrastMath.components(palette.trackpadDot)
            #expect(abs(dot.alpha - 0.18) < 0.005)
            #expect(abs(dot.red - 0.76) < 0.005)

            let muted = ContrastMath.components(palette.mutedText)
            #expect(abs(muted.alpha - 1.0) < 0.005)
            #expect(abs(muted.red - 133.0 / 255.0) < 0.005, "\(theme.rawValue).mutedText drifted")
        }
    }
}

/// sRGB relative luminance and WCAG contrast, resolved through UIKit so alpha
/// composition matches what the renderer actually shows.
enum ContrastMath {
    struct Components {
        var red: Double
        var green: Double
        var blue: Double
        var alpha: Double
    }

    static func components(_ color: Color) -> Components {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        return Components(red: Double(r), green: Double(g), blue: Double(b), alpha: Double(a))
    }

    static func composite(_ foreground: Color, over background: Color) -> Color {
        let f = components(foreground)
        let b = components(background)
        return Color(
            red: f.red * f.alpha + b.red * (1 - f.alpha),
            green: f.green * f.alpha + b.green * (1 - f.alpha),
            blue: f.blue * f.alpha + b.blue * (1 - f.alpha)
        )
    }

    static func relativeLuminance(_ color: Color) -> Double {
        let c = components(color)
        func channel(_ value: Double) -> Double {
            value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(c.red) + 0.7152 * channel(c.green) + 0.0722 * channel(c.blue)
    }

    static func ratio(of foreground: Color, on background: Color) -> Double {
        let resolved = components(foreground).alpha < 0.999
            ? composite(foreground, over: background)
            : foreground
        let a = relativeLuminance(resolved)
        let b = relativeLuminance(background)
        let lighter = max(a, b)
        let darker = min(a, b)
        return ((lighter + 0.05) / (darker + 0.05) * 100).rounded() / 100
    }

    static func hueDistanceDegrees(_ lhs: Color, _ rhs: Color) -> Double {
        let delta = abs(hueDegrees(lhs) - hueDegrees(rhs))
        return min(delta, 360 - delta)
    }

    static func hueDegrees(_ color: Color) -> Double {
        let c = components(color)
        let maxValue = max(c.red, c.green, c.blue)
        let minValue = min(c.red, c.green, c.blue)
        let span = maxValue - minValue
        guard span > 0 else { return 0 }
        let hue: Double
        if maxValue == c.red {
            hue = 60 * (((c.green - c.blue) / span).truncatingRemainder(dividingBy: 6))
        } else if maxValue == c.green {
            hue = 60 * ((c.blue - c.red) / span + 2)
        } else {
            hue = 60 * ((c.red - c.green) / span + 4)
        }
        return hue < 0 ? hue + 360 : hue
    }

    static func hexString(_ color: Color) -> String {
        let c = components(color)
        return String(
            format: "#%02X%02X%02X",
            Int((c.red * 255).rounded()),
            Int((c.green * 255).rounded()),
            Int((c.blue * 255).rounded())
        )
    }
}
