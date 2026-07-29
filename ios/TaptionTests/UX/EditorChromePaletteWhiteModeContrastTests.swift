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

    /// Dark themes that shipped before the low-blue pair. The neutral-gray ink
    /// pins below are "nothing moved" assertions about the shipped look, and
    /// `amber-shield-dark` deliberately substitutes a warm ink (a neutral gray
    /// has `B == R` and would break its own low-blue contract), so it is a new
    /// theme rather than a retune and is excluded from them.
    private static var preExistingDarkThemes: [EditorAccentTheme] {
        darkThemes.filter { $0 != .amberShieldDark }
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

    // MARK: - Owner report (666): the video top-rail `Canvas` chip
    //
    // The chip, its `Adjust` neighbour and the canvas popover's nested well and
    // numeric fields were authored as literal `Color.black.opacity(x)`. They
    // never asked the palette anything, so white mode kept a near-black box on
    // a light rail. These surfaces were outside every audit above, which only
    // reached `panelBackground` / `appBackground` / `popupBackground`.

    /// The rail the chips actually sit on is `topMenuBarBackground`, which no
    /// earlier test used as a surface at all.
    @Test func videoTopRailChipsAreLightSurfacesInWhiteMode() {
        for theme in Self.lightThemes {
            let palette = Self.palette(theme)
            let rail = palette.topMenuBarBackground
            let chip = palette.chromeChipSurface(darkBlackWash: 0.50)
            let border = palette.chromeControlBorder(darkBorderWash: 1)

            // The defect itself: the chip must not be darker than its rail.
            #expect(
                ContrastMath.relativeLuminance(chip) > ContrastMath.relativeLuminance(rail),
                "\(theme.rawValue) Canvas/Adjust chip is darker than the rail it sits on"
            )

            let label = ContrastMath.ratio(of: palette.primaryText.opacity(0.96), on: chip)
            #expect(label >= Self.textMinimum, "\(theme.rawValue) chip label is \(label):1")

            for surface in [chip, rail] {
                let ratio = ContrastMath.ratio(of: border, on: surface)
                #expect(ratio >= Self.graphicMinimum, "\(theme.rawValue) chip outline is \(ratio):1")
            }

            // Adjust chip, active state. The dark 0.72 accent wash reads as a
            // mid tone on a light rail and drops the white label under the bar;
            // white mode uses the full-strength fill instead.
            let active = ContrastMath.composite(palette.chromeChipActiveSurface, over: rail)
            let activeLabel = ContrastMath.ratio(of: Color.white, on: active)
            #expect(activeLabel >= Self.textMinimum, "\(theme.rawValue) active chip label is \(activeLabel):1")
            let activeFill = ContrastMath.ratio(of: active, on: rail)
            #expect(activeFill >= Self.graphicMinimum, "\(theme.rawValue) active chip fill is \(activeFill):1")
        }
    }

    @Test func videoCanvasPopoverWellAndFieldsClearTheBarInWhiteMode() {
        for theme in Self.lightThemes {
            let palette = Self.palette(theme)
            let panel = palette.panelBackground
            let well = palette.chromeWellSurface(darkBlackWash: 0.26)
            let field = palette.chromeChipSurface(darkBlackWash: 0.34)

            for (role, surface) in [("canvas size well", well), ("canvas numeric field", field)] {
                #expect(
                    ContrastMath.relativeLuminance(surface) > 0.5,
                    "\(theme.rawValue) \(role) is still a dark box in white mode"
                )
                let text = ContrastMath.ratio(of: palette.primaryText, on: surface)
                #expect(text >= Self.textMinimum, "\(theme.rawValue) \(role) text is \(text):1")
            }

            // Both fills sit within a hair of their host, so the 1pt outline is
            // what identifies the control: 1.4.11 applies to it on both sides.
            let wellBorder = palette.chromeControlBorder(darkBorderWash: 0.9)
            let fieldBorder = palette.chromeControlBorder(darkBorderWash: 0.86)
            let pairs: [(String, Color, [Color])] = [
                ("well outline", wellBorder, [well, panel]),
                ("field outline", fieldBorder, [field, well])
            ]
            for (role, color, surfaces) in pairs {
                for surface in surfaces {
                    let ratio = ContrastMath.ratio(of: color, on: surface)
                    #expect(ratio >= Self.graphicMinimum, "\(theme.rawValue) \(role) is \(ratio):1")
                }
            }
        }
    }

    /// Coverage gap the owner report exposed: the palette's own chrome bands
    /// (top menu rail, floating toolbars, recessed wells) carry text but were
    /// never asserted as text surfaces.
    @Test func whiteModeChromeBandsCarryTheirTextRoles() {
        for theme in Self.lightThemes {
            let palette = Self.palette(theme)
            let bands: [(String, Color)] = [
                ("topMenuBarBackground", palette.topMenuBarBackground),
                ("toolbarBackground", palette.toolbarBackground),
                ("surfaceRecessed", palette.surfaceRecessed)
            ]
            let inks: [(String, Color)] = [
                ("primaryText", palette.primaryText),
                ("secondaryText", palette.secondaryText),
                ("mutedText", palette.mutedText)
            ]
            for (band, surface) in bands {
                for (ink, color) in inks {
                    let ratio = ContrastMath.ratio(of: color, on: surface)
                    #expect(ratio >= Self.textMinimum, "\(theme.rawValue).\(ink) on \(band) is \(ratio):1")
                }
                let outline = ContrastMath.ratio(
                    of: palette.chromeControlBorder(darkBorderWash: 1),
                    on: surface
                )
                #expect(outline >= Self.graphicMinimum, "\(theme.rawValue) outline on \(band) is \(outline):1")
            }
        }
    }

    /// Mutation detection: the four call sites must actually route through the
    /// palette. Reverting any of them to its literal fails here even though the
    /// palette-level ratios above would still pass.
    @Test func videoCanvasChromeCallSitesRouteThroughThePalette() throws {
        let overlays = try Self.sourceText("Taption/UI/Release/VideoPlayerPanelOverlays.swift")
        let panel = try Self.sourceText("Taption/UI/Release/VideoPlayerPanelView.swift")

        #expect(overlays.contains("chromeChipSurface(darkBlackWash: 0.50)"))
        #expect(overlays.contains("chromeChipSurface(darkBlackWash: 0.34)"))
        #expect(overlays.contains("chromeWellSurface(darkBlackWash: 0.26)"))
        #expect(overlays.contains("chromeControlBorder(darkBorderWash: 1)"))
        #expect(overlays.contains("chromeControlBorder(darkBorderWash: 0.9)"))
        #expect(overlays.contains("chromeControlBorder(darkBorderWash: 0.86)"))
        #expect(panel.contains("chromeChipSurface(darkBlackWash: 0.50)"))
        #expect(panel.contains("chromeChipActiveSurface"))
        #expect(panel.contains("chromeControlBorder(darkBorderWash: 1)"))

        for literal in [
            ".background(Color.black.opacity(0.50))",
            ".background(Color.black.opacity(0.34))",
            ".background(Color.black.opacity(0.26))",
            "palette.border.opacity(0.9)",
            "palette.border.opacity(0.86)"
        ] {
            #expect(!overlays.contains(literal), "VideoPlayerPanelOverlays still hardcodes \(literal)")
        }
        #expect(!panel.contains("Color.black.opacity(0.50)"))
        #expect(!panel.contains("palette.accentPrimary.opacity(0.72)"))
    }

    // MARK: - Owner: floating popups go light in white mode
    //
    // `darkPopupSurface` used to render dark chrome in BOTH appearances, and
    // every popup on top of it is written as `Color.white.opacity(x)`. The
    // owner removed that exception, so the surface and its whole white-on-dark
    // content family now have to resolve through the palette.

    @Test func floatingPopupsAreLightSurfacesInWhiteMode() {
        for theme in Self.lightThemes {
            let palette = Self.palette(theme)
            let popup = palette.floatingPopupSurface

            #expect(
                ContrastMath.relativeLuminance(popup) > 0.5,
                "\(theme.rawValue) floating popup is still dark chrome in white mode"
            )
            #expect(
                ContrastMath.hexString(popup) == ContrastMath.hexString(palette.popupBackground),
                "\(theme.rawValue) floating popup drifted off the shared light popup surface"
            )

            // Ink weights the migrated popups actually use for body text.
            for weight in [0.5, 0.62, 0.68, 0.72, 0.78, 0.86, 0.88, 0.92, 1.0] {
                let ratio = ContrastMath.ratio(of: palette.chromeInk(weight), on: popup)
                #expect(ratio >= Self.textMinimum, "\(theme.rawValue) chromeInk(\(weight)) is \(ratio):1")
            }

            // Field/button outlines inside the popup.
            for weight in [0.12, 0.14, 0.16, 0.18, 0.2, 0.22, 0.24] {
                let ratio = ContrastMath.ratio(of: palette.chromeOutline(weight), on: popup)
                #expect(ratio >= Self.graphicMinimum, "\(theme.rawValue) chromeOutline(\(weight)) is \(ratio):1")
            }

            // Label on the filled accent buttons inside the popup.
            let filled = ContrastMath.composite(palette.accentPrimaryStrongFill, over: popup)
            let onPrimary = ContrastMath.ratio(of: palette.accentOnPrimary, on: filled)
            #expect(onPrimary >= Self.textMinimum, "\(theme.rawValue) popup accentOnPrimary is \(onPrimary):1")
        }
    }

    @Test func floatingPopupsKeepTheExactDarkSurfaceInDarkMode() {
        for theme in Self.darkThemes {
            let palette = Self.palette(theme)
            #expect(
                ContrastMath.hexString(palette.floatingPopupSurface) == "#3A3A3A",
                "\(theme.rawValue) floating popup moved off the shipped #3A3A3A"
            )
            #expect(
                ContrastMath.hexString(
                    palette.floatingPopupSurface(replacingDark: Color(red: 0.08, green: 0.09, blue: 0.11))
                ) == "#141719",
                "\(theme.rawValue) one-off popup literal was not returned untouched"
            )

            for weight in [0.045, 0.12, 0.5, 0.92, 1.0] {
                let ink = ContrastMath.components(palette.chromeInk(weight))
                #expect(abs(ink.alpha - weight) < 0.005, "\(theme.rawValue) chromeInk(\(weight)) alpha is \(ink.alpha)")
                #expect(min(ink.red, ink.green, ink.blue) > 0.99, "\(theme.rawValue) chromeInk is no longer a white wash")

                let wash = ContrastMath.components(palette.chromeWash(weight))
                #expect(abs(wash.alpha - weight) < 0.005, "\(theme.rawValue) chromeWash(\(weight)) alpha is \(wash.alpha)")

                let outline = ContrastMath.components(palette.chromeOutline(weight))
                #expect(abs(outline.alpha - weight) < 0.005, "\(theme.rawValue) chromeOutline(\(weight)) alpha is \(outline.alpha)")
                #expect(min(outline.red, outline.green, outline.blue) > 0.99)
            }
        }
    }

    /// Mutation detection for the migration: no popup file may hold a bare
    /// `darkPopupSurface` reference or a white-on-dark literal again.
    @Test func migratedPopupSourcesNoLongerCarryWhiteOnDarkLiterals() throws {
        let files = [
            "Taption/UI/Release/PlayheadKnobActionPopupView.swift",
            "Taption/UI/Release/ChapterNavigationListPanelView.swift",
            "Taption/UI/Release/ChapterExportShareSheet.swift",
            "Taption/UI/Common/SharedEditorPopupViews.swift",
            "Taption/UI/Release/TouchWidgetPopupViews.swift",
            "Taption/UI/Release/VoiceInputPanelComponents.swift",
            "Taption/UI/Release/SubtitleStylePanelView.swift",
            "Taption/UI/Release/SubtitleStylePanelView+Text.swift",
            "Taption/UI/Release/SubtitleStylePanelView+Speaker.swift",
            "Taption/UI/Release/SubtitleStylePanelView+Presets.swift",
            "Taption/UI/Release/SubtitleStylePanelView+Export.swift",
            "Taption/UI/Release/SubtitleStylePanelView+Background.swift",
            "Taption/UI/Release/VideoTimelinePopupViews.swift"
        ]
        for file in files {
            let source = try Self.sourceText(file)
            #expect(
                !source.contains("EditorChromePalette.darkPopupSurface"),
                "\(file) still pins the dark popup surface"
            )
            #expect(
                !source.contains("foregroundStyle(Color.white)"),
                "\(file) still paints an opaque white label"
            )
            for role in ["foregroundStyle(Color.white.opacity(", ".background(Color.white.opacity("] {
                #expect(!source.contains(role), "\(file) still uses \(role)")
            }
        }
    }

    // MARK: - Owner: low-blue (eye strain) palettes

    /// The contract is a number, not a mood: blue is strictly the smallest
    /// channel and never above 90% of red, on every token of both themes.
    @Test func lowBlueThemesKeepBlueTheSmallestChannelEverywhere() {
        for theme in LowBlueChromeContract.themes {
            let palette = Self.palette(theme)
            let tokens: [(String, Color)] = [
                ("appBackground", palette.appBackground),
                ("panelBackground", palette.panelBackground),
                ("popupBackground", palette.popupBackground),
                ("floatingPopupSurface", palette.floatingPopupSurface),
                ("surfaceRecessed", palette.surfaceRecessed),
                ("toolbarBackground", palette.toolbarBackground),
                ("topMenuBarBackground", palette.topMenuBarBackground),
                ("primaryText", palette.primaryText),
                ("secondaryText", palette.secondaryText),
                ("mutedText", palette.mutedText),
                ("accentPrimary", palette.accentPrimary),
                ("accentSecondary", palette.accentSecondary),
                ("accentWarning", palette.accentWarning),
                ("accentAlert", palette.accentAlert),
                ("infoAccentColor", palette.infoAccentColor),
                ("clipEmphasisAccent", palette.clipEmphasisAccent),
                ("destructiveAccent", palette.destructiveAccent),
                ("menuSelectionAccent", palette.menuSelectionAccent),
                ("timingEditAccent", palette.timingEditAccent),
                ("playheadRestingAccent", palette.playheadRestingAccent),
                ("playheadMovingAccent", palette.playheadMovingAccent),
                ("inactiveWaveformAccent", palette.inactiveWaveformAccent)
            ]
            for (role, color) in tokens {
                let c = ContrastMath.components(color)
                // primaryText in white mode is pure black; an achromatic zero
                // carries no blue at all and is exempt from the ordering.
                if max(c.red, c.green, c.blue) < 0.004 { continue }
                #expect(
                    LowBlueChromeContract.satisfies(red: c.red, green: c.green, blue: c.blue),
                    "\(theme.rawValue).\(role) = \(ContrastMath.hexString(color)) breaks the low-blue contract"
                )
            }
        }
    }

    /// Removing the cool half of the wheel must not cost readability. The light
    /// low-blue theme is a light theme, so every audit above already covers it;
    /// this pins the DARK one, which no other test reaches.
    @Test func lowBlueDarkThemeKeepsItsInkAndAccentsReadable() {
        let palette = Self.palette(.amberShieldDark)
        let surfaces = [
            palette.appBackground,
            palette.panelBackground,
            palette.popupBackground,
            palette.surfaceRecessed,
            palette.toolbarBackground,
            palette.topMenuBarBackground
        ]
        for surface in surfaces {
            for (role, ink) in [("primaryText", palette.primaryText), ("secondaryText", palette.secondaryText)] {
                let ratio = ContrastMath.ratio(of: ink, on: surface)
                #expect(ratio >= Self.textMinimum, "amber-shield-dark.\(role) is \(ratio):1")
            }
            for (role, accent) in [
                ("accentPrimary", palette.accentPrimary),
                ("accentWarning", palette.accentWarning),
                ("accentAlert", palette.accentAlert),
                ("destructiveAccent", palette.destructiveAccent),
                ("clipEmphasisAccent", palette.clipEmphasisAccent),
                ("playheadRestingAccent", palette.playheadRestingAccent),
                ("infoAccentColor", palette.infoAccentColor)
            ] {
                let ratio = ContrastMath.ratio(of: accent, on: surface)
                #expect(ratio >= Self.graphicMinimum, "amber-shield-dark.\(role) is \(ratio):1")
            }
        }
    }

    /// The two low-blue themes are ADDITIVE. Every previously shipped theme
    /// keeps its exact identity, so no existing user's editor changes colour
    /// on update — except `mono-contrast`, whose surface ramp the owner asked
    /// to move to a warm white (its accents and ink are untouched).
    @Test func lowBlueThemesAreAdditiveAndOnlyMonoContrastSurfacesMoved() {
        #expect(EditorAccentTheme.allCases.count == 12)
        #expect(EditorAccentTheme(rawValue: "amber-shield-light") == .amberShieldLight)
        #expect(EditorAccentTheme(rawValue: "amber-shield-dark") == .amberShieldDark)

        // Identity of every pre-existing theme.
        let shipped: [(EditorAccentTheme, String)] = [
            (.blue, "#7AA2F7"), (.orange, "#FF9E64"), (.green, "#9ECE6A"), (.yellow, "#E0AF68"),
            (.arcticBlue, "#3E63DD"), (.rosePaper, "#D42667"), (.sageStudio, "#177F53"),
            (.warmSand, "#B45309"), (.auroraContrast, "#22D3EE"), (.monoContrast, "#1D4ED8")
        ]
        for (theme, hex) in shipped {
            #expect(ContrastMath.hexString(theme.darkAccent) == hex, "\(theme.rawValue) accent moved")
        }

        // Owner: one white theme becomes warm white. `mono-contrast` is the
        // only achromatic light theme, so warming it is a pure temperature
        // change with no hue to fight.
        let warm = Self.palette(.monoContrast)
        for (role, color) in [
            ("appBackground", warm.appBackground),
            ("panelBackground", warm.panelBackground),
            ("popupBackground", warm.popupBackground),
            ("surfaceRecessed", warm.surfaceRecessed),
            ("toolbarBackground", warm.toolbarBackground)
        ] {
            let c = ContrastMath.components(color)
            #expect(
                LowBlueChromeContract.satisfies(red: c.red, green: c.green, blue: c.blue),
                "mono-contrast.\(role) = \(ContrastMath.hexString(color)) is not a warm white"
            )
        }
        // ...and the contrast theme is still a contrast theme.
        #expect(ContrastMath.ratio(of: warm.primaryText, on: warm.panelBackground) >= 12)

        // Every other light theme keeps its shipped cool/tinted surfaces.
        #expect(ContrastMath.hexString(Self.palette(.arcticBlue).panelBackground) == "#EFF3F9")
    }

    private static func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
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

            guard Self.preExistingDarkThemes.contains(theme) else { continue }
            let muted = ContrastMath.components(palette.mutedText)
            #expect(abs(muted.alpha - 1.0) < 0.005)
            #expect(abs(muted.red - 133.0 / 255.0) < 0.005, "\(theme.rawValue).mutedText drifted")
        }
    }

    /// Dark-mode regression pin for the video-canvas chrome tokens: every one
    /// of them must reproduce the exact literal its call site shipped before
    /// this pass, so no dark pixel moves.
    @Test func darkModeKeepsTheExactVideoCanvasChromeLiterals() {
        for theme in Self.darkThemes {
            let palette = Self.palette(theme)

            let blackWashes: [(String, Color, Double)] = [
                ("canvas chip", palette.chromeChipSurface(darkBlackWash: 0.50), 0.50),
                ("canvas field", palette.chromeChipSurface(darkBlackWash: 0.34), 0.34),
                ("canvas well", palette.chromeWellSurface(darkBlackWash: 0.26), 0.26)
            ]
            for (role, color, alpha) in blackWashes {
                let c = ContrastMath.components(color)
                #expect(abs(c.alpha - alpha) < 0.005, "\(theme.rawValue) \(role) alpha is \(c.alpha)")
                #expect(
                    max(c.red, c.green, c.blue) < 0.005,
                    "\(theme.rawValue) \(role) is no longer black"
                )
            }

            // `border` is `Color.white.opacity(0.16)`; the call sites multiply.
            let borderWashes: [(Double, Double)] = [(1, 0.16), (0.9, 0.144), (0.86, 0.1376)]
            for (wash, expected) in borderWashes {
                let c = ContrastMath.components(palette.chromeControlBorder(darkBorderWash: wash))
                #expect(abs(c.alpha - expected) < 0.005, "\(theme.rawValue) outline \(wash) alpha is \(c.alpha)")
                #expect(min(c.red, c.green, c.blue) > 0.99, "\(theme.rawValue) outline is no longer a white wash")
            }

            let accent = ContrastMath.components(theme.darkAccent)
            let active = ContrastMath.components(palette.chromeChipActiveSurface)
            #expect(abs(active.alpha - 0.72) < 0.005, "\(theme.rawValue) active chip alpha is \(active.alpha)")
            #expect(abs(active.red - accent.red) < 0.005, "\(theme.rawValue) active chip hue drifted")
            #expect(abs(active.green - accent.green) < 0.005, "\(theme.rawValue) active chip hue drifted")
            #expect(abs(active.blue - accent.blue) < 0.005, "\(theme.rawValue) active chip hue drifted")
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
