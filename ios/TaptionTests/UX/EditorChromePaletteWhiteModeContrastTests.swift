import SwiftUI
import Testing
import UIKit
import TaptionThemeKit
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
    @Test func popupSelectionStrokesContrastWithAllThirtySixThemeActionFills() {
        #expect(EditorAccentTheme.allCases.count == 36)
        for theme in EditorAccentTheme.allCases {
            let palette = Self.palette(theme)
            let fills = [palette.accentPrimaryStrongFill, palette.accentWarning.opacity(0.92), palette.destructiveAccent.opacity(0.92)]
            for fill in fills {
                let renderedFill = ContrastMath.composite(fill, over: palette.popupBackground)
                let stroke = palette.popupButtonSelectionStroke(on: fill)
                #expect(ContrastMath.ratio(of: stroke, on: renderedFill) >= 3,
                        "\(theme.rawValue) popup selection ring is under contrast")
                let components = ContrastMath.components(renderedFill)
                let chroma = max(components.red, max(components.green, components.blue))
                    - min(components.red, min(components.green, components.blue))
                if chroma >= 0.08, !LowBlueChromeContract.themes.contains(theme) {
                    #expect(ContrastMath.hueDistanceDegrees(stroke, renderedFill) >= 134,
                            "\(theme.rawValue) popup selection ring is not near the complementary hue")
                }
                if LowBlueChromeContract.themes.contains(theme) {
                    let components = ContrastMath.components(stroke)
                    #expect(LowBlueChromeContract.satisfies(
                        red: components.red, green: components.green, blue: components.blue
                    ))
                }
            }
        }
    }

    @Test func popupSelectionStrokeUsesTheCurrentCustomPalette() throws {
        let seed = try EditorThemeCustomPalette.factorySeed()
        let custom = try EditorThemeCustomPalette(
            baseThemeID: seed.baseThemeID,
            appearanceFamily: seed.appearanceFamily,
            splitArrangement: seed.splitArrangement,
            colors: seed.colors.mapValues { _ in "#0000FF" }
        )
        let palette = EditorChromePalette(isWhiteModeEnabled: false, accentTheme: .custom, customTheme: custom)
        let referenceYellow = Color(red: 1, green: 1, blue: 0)
        let stroke = palette.popupButtonSelectionStroke(on: referenceYellow)
        let components = ContrastMath.components(stroke)
        #expect(components.red == 0)
        #expect(components.green == 0)
        #expect(components.blue == 1)
        #expect(ContrastMath.ratio(of: stroke, on: referenceYellow) >= 8)
    }

    @Test func popupSelectionStrokeSupportsNeutralCustomPalettesAndRejectsTheOldWhiteRing() throws {
        let seed = try EditorThemeCustomPalette.factorySeed()
        let custom = try EditorThemeCustomPalette(
            baseThemeID: seed.baseThemeID,
            appearanceFamily: seed.appearanceFamily,
            splitArrangement: seed.splitArrangement,
            colors: seed.colors.mapValues { _ in "#888888" }
        )
        let palette = EditorChromePalette(isWhiteModeEnabled: false, accentTheme: .custom, customTheme: custom)
        let fill = palette.accentWarning.opacity(0.92)
        let renderedFill = ContrastMath.composite(fill, over: palette.popupBackground)
        let stroke = palette.popupButtonSelectionStroke(on: fill)
        #expect(ContrastMath.ratio(of: stroke, on: renderedFill) >= 3)
        #expect(ContrastMath.ratio(of: .white, on: .yellow) < 3)
        #expect(ContrastMath.ratio(of: palette.popupButtonSelectionStroke(on: .yellow), on: .yellow) >= 3)
    }

    @Test func valueChromePrimaryTextContrastsWithBadgeBackgroundAcrossAllThirtySixThemes() {
        #expect(EditorAccentTheme.allCases.count == 36)
        for theme in EditorAccentTheme.allCases {
            let palette = Self.palette(theme)
            let background = ContrastMath.composite(palette.badgeBackground, over: palette.popupBackground)
            let ratio = ContrastMath.ratio(of: palette.primaryText, on: background)
            #expect(
                ratio >= 4.5,
                "\(theme.rawValue) value-chrome primaryText on badgeBackground contrast \(ratio) < 4.5"
            )
        }
    }

    private static let textMinimum = 4.5
    private static let graphicMinimum = 3.0
    private static let decorativeMinimum = 1.6

    private static var lightThemes: [EditorAccentTheme] {
        EditorAccentTheme.allCases.filter(\.prefersLightAppearance)
    }

    private static var darkThemes: [EditorAccentTheme] {
        EditorAccentTheme.allCases.filter { !$0.prefersLightAppearance }
    }

    private static var standardLightThemes: [EditorAccentTheme] {
        lightThemes.filter { !$0.usesDarkTouchWidgetAppearance }
    }

    private static var splitThemes: [EditorAccentTheme] {
        lightThemes.filter(\.usesDarkTouchWidgetAppearance)
    }

    private static func palette(_ theme: EditorAccentTheme) -> EditorChromePalette {
        EditorChromePalette(isWhiteModeEnabled: theme.prefersLightAppearance, accentTheme: theme)
    }

    @Test func subtitleMoveChromeUsesResolvedNeutralRolesWithTextContrast() {
        for theme in EditorAccentTheme.allCases {
            let palette = Self.palette(theme)
            let expectedFill = theme.prefersLightAppearance
                ? palette.primaryText
                : palette.surfaceRecessed
            let expectedText = theme.prefersLightAppearance
                ? palette.appBackground
                : palette.primaryText

            #expect(palette.subtitleMoveFill == expectedFill)
            #expect(palette.subtitleMoveText == expectedText)
            #expect(
                ContrastMath.relativeLuminance(palette.subtitleMoveFill)
                    < ContrastMath.relativeLuminance(palette.subtitleMoveText)
            )
            #expect(
                ContrastMath.ratio(
                    of: palette.subtitleMoveText,
                    on: palette.subtitleMoveFill
                ) >= Self.textMinimum,
                "\(theme.rawValue) subtitle move chrome is under contrast"
            )
        }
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
                ("playbackPlayAccent", palette.playbackPlayAccent, [palette.controlIslandBackground]),
                ("playbackStopAccent", palette.playbackStopAccent, [palette.controlIslandBackground]),
                ("accentPrimaryStroke", palette.accentPrimaryStroke, panelAndApp),
                ("accentPrimaryStrongFill", palette.accentPrimaryStrongFill, panelAndApp),
                ("selectedGapStroke", palette.selectedGapStroke, panelAndApp),
                ("gapStroke", palette.gapStroke, [palette.appBackground, palette.surfaceRecessed]),
                ("border", palette.border, panelAndApp),
                ("waveformAccent", palette.waveformAccent, [palette.surfaceRecessed, palette.appBackground]),
                ("inactiveWaveformAccent", palette.inactiveWaveformAccent, [palette.surfaceRecessed, palette.appBackground]),
                ("accentTrackpadTouchStroke", palette.accentTrackpadTouchStroke, [palette.touchWidgetBase]),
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
                (
                    "touchWidgetBorder",
                    palette.touchWidgetBorder,
                    theme.usesDarkTouchWidgetAppearance
                        ? [palette.touchWidgetBase]
                        : [palette.touchWidgetBase, palette.appBackground]
                ),
                (
                    "trackpadDot",
                    palette.trackpadDot,
                    [theme.usesDarkTouchWidgetAppearance
                        ? palette.touchWidgetBase
                        : palette.surfaceRecessed]
                )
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
        // UIS015B F17: the Canvas numeric fields moved to the shared
        // `taptionTextFieldChrome`, so their 0.34 chip / 0.86 border literals are gone.
        #expect(overlays.contains("chromeWellSurface(darkBlackWash: 0.26)"))
        #expect(overlays.contains("chromeControlBorder(darkBorderWash: 1)"))
        #expect(overlays.contains("chromeControlBorder(darkBorderWash: 0.9)"))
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

    @Test func darkFloatingPopupsUseEachThemesRaisedSurface() {
        var surfaces = Set<String>()
        for theme in Self.darkThemes {
            let palette = Self.palette(theme)
            surfaces.insert(ContrastMath.hexString(palette.floatingPopupSurface))
            #expect(
                ContrastMath.hexString(palette.floatingPopupSurface)
                    == ContrastMath.hexString(palette.popupBackground),
                "\(theme.rawValue) floating popup is not the raised theme surface"
            )
            #expect(
                ContrastMath.hexString(
                    palette.floatingPopupSurface(replacingDark: Color(red: 0.08, green: 0.09, blue: 0.11))
                ) == ContrastMath.hexString(palette.popupBackground),
                "\(theme.rawValue) one-off popup bypassed the raised theme surface"
            )

            for ink in [palette.primaryText, palette.secondaryText, palette.mutedText] {
                #expect(
                    ContrastMath.ratio(of: ink, on: palette.floatingPopupSurface) >= Self.textMinimum
                )
            }
        }
        #expect(surfaces.count == Self.darkThemes.count)
    }

    /// Mutation detection for the migration: no popup file may hold a bare
    /// `darkPopupSurface` reference or a white-on-dark literal again.
    @Test func migratedPopupSourcesNoLongerCarryWhiteOnDarkLiterals() throws {
        let files = [
            "Taption/UI/Release/PlayheadKnobActionPopupView.swift",
            "Taption/UI/Release/ChapterNavigationListPanelView.swift",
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

        let canvas = try Self.sourceText("Taption/UI/Release/EditorCanvasView.swift")
        #expect(!canvas.contains("EditorChromePalette.darkPopupSurface"))
        #expect(canvas.contains(".taptionMainScreenPopupChrome("))
    }

    // MARK: - Owner: low-blue (eye strain) palettes

    /// The contract is a number, not a mood: blue is strictly the smallest
    /// channel and never above 90% of red on both themes. The playhead is the
    /// explicit exception: its newer contract is the exact RGB inverse of the
    /// main background, which necessarily restores blue where the inverse has it.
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

            let handles = theme.boundaryHandleColors
            for (role, color) in [
                ("arrowIdle", handles.arrowIdle),
                ("diamondIdle", handles.diamondIdle),
                ("arrowSelected", handles.arrowSelected),
                ("diamondSelected", handles.diamondSelected),
                ("mergePreview", handles.mergePreview),
                ("moving", handles.moving),
                ("error", handles.error)
            ] {
                #expect(
                    LowBlueChromeContract.satisfies(
                        red: color.red,
                        green: color.green,
                        blue: color.blue
                    ),
                    "\(theme.rawValue).boundaryHandleColors.\(role) breaks the low-blue contract"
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

    @Test func lowBlueAndSplitThemePersistenceValuesStayMigrationSafe() {
        #expect(EditorAccentTheme.allCases.count == 36)
        #expect(EditorAccentTheme(rawValue: "violet-noir") == .violetNoir)
        #expect(EditorAccentTheme(rawValue: "lavender-fog") == .lavenderFog)
        #expect(EditorAccentTheme(rawValue: "amber-shield-light") == .amberShieldLight)
        #expect(EditorAccentTheme(rawValue: "amber-shield-dark") == .amberShieldDark)
        #expect(EditorAccentTheme(rawValue: "cobalt-split") == .cobaltSplit)
        #expect(EditorAccentTheme(rawValue: "blueprint-dark") == .blueprintDark)
        #expect(EditorAccentTheme(rawValue: "pastel-mono-light") == .pastelMonoLight)
        #expect(EditorAccentTheme(rawValue: "pastel-sky-split") == .pastelSkySplit)
        #expect(EditorAccentTheme(rawValue: "electric-lime-dark") == .electricLimeDark)
        #expect(EditorAccentTheme(rawValue: "neon-pulse-dark") == .neonPulseDark)
        #expect(EditorAccentTheme(rawValue: "hanji-warm-light") == .hanjiWarmLight)
        #expect(EditorAccentTheme(rawValue: "forest-canopy-light") == .forestCanopyLight)
        #expect(EditorAccentTheme(rawValue: "moonlit-sea-split") == .moonlitSeaSplit)
        #expect(EditorAccentTheme(rawValue: "desert-sun-split") == .desertSunSplit)
        // The three retired split palettes decode to nil, which the settings
        // decoder already resolves to the `.blue` default — no migration code.
        #expect(EditorAccentTheme(rawValue: "rose-split") == nil)
        #expect(EditorAccentTheme(rawValue: "sage-split") == nil)
        #expect(EditorAccentTheme(rawValue: "sand-split") == nil)
    }

    // MARK: - Owner (667): the "ㄴ" layout handles

    /// The instruction is "화이트 모드에서 ㄴ 핸들은 전부 흰색으로 통일" — one
    /// white, on every one of them. Before this pass the three render sites
    /// each multiplied a dark navy literal over the shape in white mode, so the
    /// handle that is white on the dark video went navy on the light one.
    ///
    /// Every light theme must resolve the SAME token, and that token must be
    /// opaque white: if any theme, or any site, drifts to a different color the
    /// unification is gone and this fails.
    @Test func layoutCornerHandlesStayOpaqueAndPastelMonoAvoidsPureWhite() {
        var resolved = Set<String>()
        for theme in Self.lightThemes {
            let palette = Self.palette(theme)
            let c = ContrastMath.components(palette.layoutCornerHandleStroke)
            if theme == .pastelMonoLight {
                #expect(ContrastMath.hexString(palette.layoutCornerHandleStroke) == "#F0F0F0")
            } else {
                #expect(
                    min(c.red, c.green, c.blue) > 0.99,
                    "\(theme.rawValue) ㄴ handle is \(ContrastMath.hexString(palette.layoutCornerHandleStroke))"
                )
            }
            #expect(abs(c.alpha - 1.0) < 0.005, "\(theme.rawValue) ㄴ handle alpha is \(c.alpha)")
            resolved.insert("\(ContrastMath.hexString(palette.layoutCornerHandleStroke))@\(c.alpha)")
        }
        #expect(resolved == ["#FFFFFF@1.0", "#F0F0F0@1.0"])
    }

    /// Dark mode is untouched: the shape keeps the 85% white wash it shipped.
    @Test func layoutCornerHandleKeepsItsShippedDarkWash() {
        for theme in Self.darkThemes {
            let c = ContrastMath.components(Self.palette(theme).layoutCornerHandleStroke)
            #expect(abs(c.alpha - 0.85) < 0.005, "\(theme.rawValue) ㄴ handle alpha is \(c.alpha)")
            #expect(min(c.red, c.green, c.blue) > 0.99, "\(theme.rawValue) ㄴ handle is no longer a white wash")
        }
    }

    /// Mutation detection for the "전부" clause. There are exactly two ㄴ
    /// render sites and both go through the one `LShapeHandle`, which is
    /// the only place allowed to name a color for it. A re-introduced
    /// `colorMultiply` — the exact mechanism that made them navy — fails here.
    @Test func everyLayoutHandleSiteTakesItsColorFromTheOneToken() throws {
        let handleFile = "Taption/UI/Release/EditorWidgetLayoutHandleView.swift"
        let editModeFile = "Taption/UI/Release/Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift"

        let handleSource = try Self.packedSourceText(handleFile)
        let editModeSource = try Self.packedSourceText(editModeFile)

        let renderSites = handleSource.components(separatedBy: "LShapeHandle(isActive:").count - 1
            + editModeSource.components(separatedBy: "LShapeHandle(isActive:").count - 1
        #expect(renderSites == 2, "expected 2 ㄴ handle render sites, found \(renderSites)")

        for (file, source) in [(handleFile, handleSource), (editModeFile, editModeSource)] {
            #expect(!source.contains("colorMultiply"), "\(file) tints the ㄴ handle again")
            #expect(
                !source.contains("Color(red:0.12,green:0.15,blue:0.19)"),
                "\(file) still carries the white-mode navy handle literal"
            )
        }

        // Exactly one place names the resting color, and it is the token.
        let tokenReferences = handleSource
            .components(separatedBy: "palette.layoutCornerHandleStroke").count - 1
        #expect(tokenReferences == 1, "the ㄴ handle color is named \(tokenReferences) times, expected 1")
        #expect(!editModeSource.contains("layoutCornerHandleStroke"))
    }

    // MARK: - Owner (667): scroll surfaces take the trackpad's surface

    /// "스크롤 배경은 터치패드 배경으로 전부 변경". In white mode every scroll
    /// surface resolves to exactly the color the timeline trackpad paints
    /// (`TimelineTrackpadView` fills `touchWidgetBase`), whatever the call
    /// site used to sit on.
    @Test func standardWhiteModeScrollSurfacesAreExactlyTheTrackpadSurface() {
        for theme in Self.standardLightThemes {
            let palette = Self.palette(theme)
            let shippedCallSiteDarks: [(String, Color)] = [
                ("inherited", Color.clear),
                ("panelBackground", palette.panelBackground),
                ("popupBackground", palette.popupBackground),
                ("appBackground", palette.appBackground),
                ("chromeWash(0.055)", palette.chromeWash(0.055))
            ]
            for (role, darkSurface) in shippedCallSiteDarks {
                let resolved = palette.scrollSurface(replacingDark: darkSurface)
                #expect(
                    ContrastMath.hexString(resolved) == ContrastMath.hexString(palette.touchWidgetBase),
                    "\(theme.rawValue) scroll surface from \(role) is \(ContrastMath.hexString(resolved))"
                )
                let alpha = ContrastMath.components(resolved).alpha
                #expect(abs(alpha - 1.0) < 0.005, "\(theme.rawValue) scroll surface from \(role) is translucent")
            }
        }
    }

    @Test func everySplitThemeBottomMenuIconFollowsItsActualLowerSurface() {
        let expectedDarkLower: [EditorAccentTheme] = [
            .auroraContrast,
            .fluorescentSplit,
            .neonSplit,
            .moonlitSeaSplit,
            .pastelSkySplit,
            .desertSunSplit
        ]
        #expect(
            EditorAccentTheme.splitThemes.filter(\.usesDarkTouchWidgetAppearance)
                == expectedDarkLower
        )

        for theme in EditorAccentTheme.splitThemes {
            let palette = Self.palette(theme)
            let background = palette.bottomMenuBackground
            let defaultIcon = ContrastMath.composite(
                palette.bottomMenuIconDefault,
                over: background
            )
            let backgroundLuminance = ContrastMath.relativeLuminance(background)
            let iconLuminance = ContrastMath.relativeLuminance(defaultIcon)

            if theme.usesDarkTouchWidgetAppearance {
                #expect(
                    iconLuminance > backgroundLuminance,
                    "\(theme.rawValue) did not use a light icon on its dark lower menu"
                )
            } else {
                #expect(
                    iconLuminance < backgroundLuminance,
                    "\(theme.rawValue) did not use a dark icon on its light lower menu"
                )
            }

            #expect(
                ContrastMath.ratio(of: palette.bottomMenuIconDefault, on: background)
                    >= Self.graphicMinimum,
                "\(theme.rawValue) default bottom icon is under contrast"
            )
            #expect(
                ContrastMath.ratio(of: palette.bottomMenuIconSelected, on: background)
                    >= Self.graphicMinimum,
                "\(theme.rawValue) selected bottom icon is under contrast"
            )
            #expect(
                ContrastMath.ratio(of: palette.bottomMenuIconProgress, on: background)
                    >= Self.graphicMinimum,
                "\(theme.rawValue) progress bottom icon is under contrast"
            )
            #expect(
                ContrastMath.ratio(of: palette.bottomMenuIconError, on: background)
                    >= Self.decorativeMinimum,
                "\(theme.rawValue) error bottom icon is under contrast"
            )
            #expect(
                ContrastMath.ratio(of: palette.bottomMenuIconDisabled, on: background)
                    >= Self.decorativeMinimum,
                "\(theme.rawValue) disabled bottom icon disappears"
            )
        }
    }

    @Test func lightUpperSplitModeKeepsDirectControlSurfacesDarker() {
        for theme in Self.splitThemes {
            let palette = Self.palette(theme)
            let scrollSurface = palette.scrollSurface(replacingDark: .clear)
            #expect(palette.isWhiteModeEnabled)
            #expect(
                ContrastMath.relativeLuminance(palette.touchWidgetBase)
                    < ContrastMath.relativeLuminance(palette.appBackground),
                "\(theme.rawValue) touch widget is not darker than the upper editor"
            )
            #expect(
                ContrastMath.relativeLuminance(palette.appBackground) > 0.65,
                "\(theme.rawValue) app surface is not light"
            )
            #expect(
                ContrastMath.relativeLuminance(scrollSurface) > 0.65,
                "\(theme.rawValue) scroll surface inherited the dark touch widget"
            )
            #expect(
                ContrastMath.hexString(palette.bottomMenuBackground)
                    == ContrastMath.hexString(palette.touchWidgetBase),
                "\(theme.rawValue) bottom menu did not inherit the dark control material"
            )
            #expect(
                ContrastMath.hexString(palette.controlIslandBackground)
                    == ContrastMath.hexString(palette.touchWidgetBase),
                "\(theme.rawValue) control island did not inherit the dark material"
            )
        }
    }

    /// Dark is byte-identical per call site. The dark trackpad base is a 1.8%
    /// white wash meant to sit ON a panel, so unifying dark onto it would make
    /// every scroll view transparent rather than "the same as the trackpad" —
    /// which is why the owner's white-mode clause is not extended there.
    @Test func darkScrollSurfacesKeepEveryShippedCallSiteColor() {
        for theme in Self.darkThemes {
            let palette = Self.palette(theme)
            for surface in [
                Color.clear,
                palette.panelBackground,
                palette.popupBackground,
                palette.appBackground,
                palette.chromeWash(0.055)
            ] {
                let resolved = palette.scrollSurface(replacingDark: surface)
                let a = ContrastMath.components(resolved)
                let b = ContrastMath.components(surface)
                #expect(abs(a.red - b.red) < 0.001, "\(theme.rawValue) dark scroll surface moved")
                #expect(abs(a.green - b.green) < 0.001, "\(theme.rawValue) dark scroll surface moved")
                #expect(abs(a.blue - b.blue) < 0.001, "\(theme.rawValue) dark scroll surface moved")
                #expect(abs(a.alpha - b.alpha) < 0.001, "\(theme.rawValue) dark scroll surface moved")
            }
        }
    }

    /// The scroll surface is now the largest painted area in the editor, so the
    /// audit that used to cover it has to keep covering it. Pinning it at or
    /// above `appBackground` in luminance is what makes that automatic: every
    /// "clears the bar on appBackground" assertion above transfers unchanged.
    @Test func whiteModeScrollSurfaceIsNeverDarkerThanTheAppBackground() {
        for theme in Self.lightThemes {
            let palette = Self.palette(theme)
            let scroll = ContrastMath.relativeLuminance(
                palette.scrollSurface(replacingDark: .clear)
            )
            let app = ContrastMath.relativeLuminance(palette.appBackground)
            #expect(
                scroll >= app,
                "\(theme.rawValue) scroll surface \(scroll) is darker than its app background \(app)"
            )
        }
    }

    /// ...and the text that actually renders on it clears the bars directly,
    /// not only by inheritance from the line above.
    @Test func whiteModeInkClearsTheBarOnTheScrollSurface() {
        for theme in Self.lightThemes {
            let palette = Self.palette(theme)
            let surface = palette.scrollSurface(replacingDark: .clear)
            for (role, ink) in [
                ("primaryText", palette.primaryText),
                ("secondaryText", palette.secondaryText),
                ("mutedText", palette.mutedText),
                ("faintText", palette.faintText)
            ] {
                let ratio = ContrastMath.ratio(of: ink, on: surface)
                #expect(ratio >= Self.textMinimum, "\(theme.rawValue).\(role) on the scroll surface is \(ratio):1")
            }
            for (role, graphic) in [
                ("border", palette.border),
                ("accentPrimary", palette.accentPrimary),
                ("infoAccentColor", palette.infoAccentColor)
            ] {
                let ratio = ContrastMath.ratio(of: graphic, on: surface)
                #expect(ratio >= Self.graphicMinimum, "\(theme.rawValue).\(role) on the scroll surface is \(ratio):1")
            }
        }
    }

    /// The trackpad surface was a single hardcoded cool gray for all six light
    /// themes. That was invisible while the trackpad was its only consumer;
    /// now that it paints the scroll surfaces it has to belong to each theme's
    /// own family — otherwise `warm-sand`, `mono-contrast` and the low-blue
    /// `amber-shield-light` would repaint most of the editor cool.
    @Test func whiteModeScrollSurfaceBelongsToItsOwnThemeFamily() {
        var seen = Set<String>()
        for theme in Self.standardLightThemes {
            let palette = Self.palette(theme)
            seen.insert(
                ContrastMath.hexString(palette.scrollSurface(replacingDark: .clear))
            )
        }
        #expect(
            seen.count == Self.standardLightThemes.count,
            "standard light themes share a scroll surface: \(seen)"
        )

        // The Ivory Compass default is warm-white RANK 1: the brightest, most
        // neutral paper of the six-step ramp, and still never a glowing pure
        // white.
        #expect(ContrastMath.hexString(Self.palette(.arcticBlue).touchWidgetBase) == "#F9F7F6")

        // The warm themes are warm here too...
        for theme in [EditorAccentTheme.warmSand, .amberShieldLight] {
            let palette = Self.palette(theme)
            let c = ContrastMath.components(
                palette.scrollSurface(replacingDark: .clear)
            )
            #expect(
                c.blue < c.red,
                "\(theme.rawValue) scroll surface is cool: \(ContrastMath.hexString(palette.touchWidgetBase))"
            )
        }

        // Mint Monolith is the inverse split: its upper editor remains dark,
        // while the lower control/trackpad material is a warm porcelain.
        let monoTouch = ContrastMath.components(Self.palette(.monoContrast).touchWidgetBase)
        #expect(monoTouch.blue < monoTouch.red)

        // ...and the low-blue light theme satisfies its own numeric contract on
        // it. (The dark half of that pair is excluded by construction: its
        // trackpad base is an achromatic white wash over a warm panel, not a
        // surface color, so the channel ordering does not apply.)
        let lowBlue = Self.palette(.amberShieldLight)
        let c = ContrastMath.components(lowBlue.touchWidgetBase)
        #expect(
            LowBlueChromeContract.satisfies(red: c.red, green: c.green, blue: c.blue),
            "amber-shield-light scroll surface \(ContrastMath.hexString(lowBlue.touchWidgetBase)) breaks the low-blue contract"
        )
    }

    /// Mutation detection for the "전부" clause of instruction 2: every file
    /// that owns a scrollable surface must route it through the token. A
    /// reverted call site drops out of this list and fails.
    @Test func everyScrollSurfaceFileRoutesThroughTheToken() throws {
        let files = [
            "Taption/UI/Release/SubtitleEditorPanelView.swift",
            "Taption/UI/Release/KeyboardShortcutsHelpView.swift",
            "Taption/UI/Release/VideoPlayerPanelOverlays.swift",
            "Taption/UI/Release/ChapterNavigationListPanelView.swift",
            "Taption/UI/Release/Components/Help/HelpScreenView.swift",
            "Taption/UI/Release/VideoTimelinePopupViews.swift",
            "Taption/UI/Common/SharedEditorHomeViews.swift",
            "Taption/UI/Release/SubtitleStylePanelView.swift",
            "Taption/UI/Release/SubtitleStylePanelView+Speaker.swift",
            "Taption/UI/Release/SubtitleStylePanelView+Presets.swift",
            "Taption/UI/Release/SubtitleEditorRowComponents.swift"
        ]
        for file in files {
            let source = try Self.packedSourceText(file)
            #expect(source.contains("scrollSurface(replacingDark:"), "\(file) no longer routes its scroll surface")
        }

        // The two style libraries had near-black card literals behind their
        // scroll bodies; a light scroll surface on a black card is worse than
        // either, so those cards are migrated too.
        for file in [
            "Taption/UI/Release/SubtitleStylePanelView+Speaker.swift",
            "Taption/UI/Release/SubtitleStylePanelView+Presets.swift"
        ] {
            let source = try Self.packedSourceText(file)
            #expect(
                !source.contains(".background(Color(red:0.05,green:0.053,blue:0.058))"),
                "\(file) still pins a near-black card in white mode"
            )
        }

        // The trackpad itself is the reference surface, so it must still be the
        // thing the scroll surfaces are matching.
        let trackpad = try Self.packedSourceText("Taption/UI/Release/TimelineTrackpadView.swift")
        #expect(trackpad.contains("palette.touchWidgetBase"), "the trackpad no longer paints touchWidgetBase")
    }

    @Test func settingsPopupMatchesItsFooterAndAutoCaptionItemSurfaces() throws {
        let popup = try Self.packedSourceText(
            "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift"
        )
        let rows = try Self.packedSourceText(
            "Taption/UI/Release/SettingsRelease/EditorSettingsPopupComponents.swift"
        )
        let autoCaption = try Self.packedSourceText(
            "Taption/UI/Common/SharedEditorBottomMenuSTTViews.swift"
        )

        #expect(popup.contains(".background(chromeStyle.cardBackground)"))
        #expect(!popup.contains("scrollSurface(replacingDark:"))
        #expect(rows.contains(
            ".background(editorInterfaceSettings.palette.chromeWash(0.035))"
        ))
        #expect(autoCaption.contains(
            ":editorInterfaceSettings.palette.chromeWash(0.035)"
        ))

        for theme in EditorAccentTheme.allCases {
            let palette = Self.palette(theme)
            let rowSurface = ContrastMath.composite(
                palette.chromeWash(0.035),
                over: palette.cardBackground
            )
            for (role, ink, minimum) in [
                ("primary", palette.primaryText, Self.textMinimum),
                ("secondary", palette.secondaryText, Self.textMinimum),
                ("muted", palette.mutedText, Self.graphicMinimum)
            ] {
                let ratio = ContrastMath.ratio(of: ink, on: rowSurface)
                #expect(
                    ratio >= minimum,
                    "\(theme.rawValue) settings \(role) text is \(ratio):1"
                )
            }
        }
    }

    /// Source text with every whitespace run removed, so a substring check
    /// cannot false-pass (or false-fail) merely because a call site wrapped
    /// across lines.
    private static func packedSourceText(_ path: String) throws -> String {
        try sourceText(path).components(separatedBy: .whitespacesAndNewlines).joined()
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

    @Test func darkPalettesUseLayeredSurfacesAndReadableInk() {
        for theme in Self.darkThemes {
            let palette = Self.palette(theme)
            #expect(!palette.isWhiteModeEnabled)

            let recessed = ContrastMath.relativeLuminance(palette.surfaceRecessed)
            let app = ContrastMath.relativeLuminance(palette.appBackground)
            let panel = ContrastMath.relativeLuminance(palette.panelBackground)
            let popup = ContrastMath.relativeLuminance(palette.popupBackground)
            #expect(recessed < app, "\(theme.rawValue) recessed surface is not below the base")
            #expect(app < panel, "\(theme.rawValue) panel is not raised above the base")
            #expect(panel < popup, "\(theme.rawValue) popup is not raised above the panel")

            for surface in [
                palette.appBackground,
                palette.panelBackground,
                palette.popupBackground,
                palette.surfaceRecessed,
                palette.toolbarBackground,
                palette.topMenuBarBackground
            ] {
                for (role, ink) in [
                    ("primaryText", palette.primaryText),
                    ("secondaryText", palette.secondaryText),
                    ("mutedText", palette.mutedText)
                ] {
                    let ratio = ContrastMath.ratio(of: ink, on: surface)
                    #expect(ratio >= Self.textMinimum, "\(theme.rawValue).\(role) is \(ratio):1")
                }
            }

            let graphics: [(String, Color, Color)] = [
                ("border", palette.border, palette.panelBackground),
                ("touchWidgetBorder", palette.touchWidgetBorder, palette.touchWidgetBase),
                ("inactiveSegmentStroke", palette.inactiveSegmentStroke, palette.inactiveSegmentFill),
                ("subtleControlStroke", palette.subtleControlStroke, palette.subtleControlFill)
            ]
            for (role, stroke, surface) in graphics {
                let ratio = ContrastMath.ratio(of: stroke, on: surface)
                #expect(ratio >= Self.graphicMinimum, "\(theme.rawValue).\(role) is \(ratio):1")
            }
        }
    }

    @Test func videoCanvasChromeUsesSemanticSurfacesInEveryMode() {
        for theme in Self.darkThemes {
            let palette = Self.palette(theme)
            #expect(palette.chromeChipSurface(darkBlackWash: 0.50) == palette.subtleControlFill)
            #expect(palette.chromeChipSurface(darkBlackWash: 0.34) == palette.subtleControlFill)
            #expect(palette.chromeWellSurface(darkBlackWash: 0.26) == palette.surfaceRecessed)
            #expect(palette.chromeControlBorder(darkBorderWash: 0.9) == palette.subtleControlStroke)
            #expect(palette.chromeChipActiveSurface == palette.accentPrimaryStrongFill)
            #expect(
                ContrastMath.ratio(
                    of: palette.accentOnPrimary,
                    on: palette.chromeChipActiveSurface
                ) >= Self.textMinimum
            )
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
