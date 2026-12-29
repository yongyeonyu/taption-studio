import SwiftUI
import Testing
import UIKit
import TaptionThemeKit
@testable import Taption

/// UXD015H-A: WCAG 2.2 audit of the RENDERED chrome roles for all 36 shipped
/// themes and the shipped custom default, in the one appearance each resolves
/// to (`whiteModeEnabled == prefersLightAppearance`).
///
/// The package suite (`EditorThemeContrastPolicyTests`) guards the raw leaf
/// table; this suite guards what `EditorChromePalette` adds on top: literal
/// greys and washes, alpha-composited fills, polarity routing for split
/// themes, `accentOnPrimary`, toggles and transport-mode synthesis. The same
/// matrix is exported for review by `ios/Scripts/audit_theme_contrast.py`.
///
/// Every Taption text token is 10-18 pt at <= semibold, i.e. normal text in
/// WCAG terms, so every text pair uses 4.5:1; non-text graphics use 3:1.
/// Disabled controls keep the documented >= 2:1 floor.
@MainActor
struct EditorChromePaletteWCAGContrastTests {
    private static let text = EditorThemeContrastPolicy.textMinimum
    private static let graphic = EditorThemeContrastPolicy.nonTextMinimum
    private static let inactiveFloor = 2.0

    private struct Pair {
        let role: String
        let minimum: Double
        let foreground: Color
        let background: Color
    }

    private static func palettes() throws -> [(String, EditorChromePalette)] {
        var result = EditorAccentTheme.allCases.map {
            ($0.rawValue, EditorChromePalette(isWhiteModeEnabled: $0.prefersLightAppearance, accentTheme: $0))
        }
        let seed = try EditorThemeCustomPalette.factorySeed()
        result.append(("custom-default", EditorChromePalette(
            isWhiteModeEnabled: seed.appearanceFamily == "light",
            accentTheme: .custom,
            customTheme: seed
        )))
        return result
    }

    private static func pairs(_ p: EditorChromePalette) -> [Pair] {
        func over(_ layer: Color, _ base: Color) -> Color { ContrastMath.composite(layer, over: base) }
        let upper = [p.appBackground, p.panelBackground, p.popupBackground, p.toolbarBackground]
        var pairs: [Pair] = []
        func add(_ role: String, _ minimum: Double, _ fg: Color, _ bgs: [Color]) {
            for bg in bgs { pairs.append(Pair(role: role, minimum: minimum, foreground: fg, background: bg)) }
        }
        // SC 1.4.3 text.
        add("primaryText", text, p.primaryText, upper + [p.topMenuBarBackground, p.surfaceRecessed])
        add("secondaryText", text, p.secondaryText, upper + [p.surfaceRecessed])
        add("mutedText", text, p.mutedText, upper)
        add("faintText(placeholder)", text, p.faintText, upper)
        add("accentPrimary(link)", text, p.accentPrimary, [p.panelBackground, p.popupBackground, p.appBackground])
        add("infoAccentColor(link)", text, p.infoAccentColor, [p.panelBackground, p.popupBackground, p.appBackground])
        add("destructiveAccent(status)", text, p.destructiveAccent, [p.panelBackground, p.popupBackground])
        add("accentWarning(status)", text, p.accentWarning, [p.panelBackground, p.popupBackground])
        add("accentAlert(status)", text, p.accentAlert, [p.panelBackground, p.popupBackground])
        add("queueCompletedFilename", text, p.queueCompletedFilename, [p.controlIslandBackground])
        add("queueFailedFilename", text, p.queueFailedFilename, [p.controlIslandBackground])
        add("queueNoSpeechFilename", text, p.queueNoSpeechFilename, [p.controlIslandBackground])
        add("controlIslandPrimaryText", text, p.controlIslandPrimaryText, [p.controlIslandBackground])
        add("controlIslandMutedText", text, p.controlIslandMutedText, [p.controlIslandBackground])
        add("accentOnPrimary(button label)", text, p.accentOnPrimary, [p.accentPrimaryStrongFill])
        add("canvas grid and adjust", graphic, p.accentOnPrimary, [p.chromeChipActiveSurface])
        add("rotation glyph", graphic, EditorChromePalette.opaqueFillInk(on: p.menuSelectionAccent), [p.menuSelectionAccent])
        add("transport glyph", graphic, p.controlIslandPrimaryText, [over(p.controlIslandSubtleFill, p.controlIslandBackground)])
        for enabled in [true, false] {
            let colors = p.chapterCopyColors(isEnabled: enabled)
            add("chapterCopy(\(enabled))", text, colors.ink, [colors.fill])
        }
        add("subtitleMoveText", text, p.subtitleMoveText, [p.subtitleMoveFill])
        add("subtitleMoveModeControlInk", text, p.subtitleMoveModeControlInk, [p.subtitleMoveModeControlFill])
        add("rowText on rowSelectionFill", text, p.primaryText, [over(p.rowSelectionFill, p.panelBackground)])
        add("chipText on selectedControlFill", text, p.primaryText,
            [over(p.selectedControlFill, p.toolbarBackground), over(p.selectedControlFill, p.popupBackground)])
        add("rowText on subtitleEditorSelectionFill", text, p.primaryText,
            [over(p.subtitleEditorSelectionFill, p.panelBackground)])
        add("controlIslandText on selected fill", text, p.controlIslandPrimaryText,
            [over(p.controlIslandSelectedFill, p.controlIslandBackground)])
        add("rowText on moveModeEditorRowFill", text, p.primaryText,
            [over(p.subtitleMoveModeEditorRowFill, p.subtitleMoveModeEditorBackground)])

        // SC 1.4.11 component boundaries and states.
        add("border", graphic, p.border, [p.panelBackground, p.appBackground, p.popupBackground])
        add("subtleControlStroke", graphic, p.subtleControlStroke, [p.subtleControlFill, p.panelBackground, p.popupBackground])
        add("inactiveSegmentStroke", graphic, p.inactiveSegmentStroke, [p.inactiveSegmentFill, p.appBackground])
        add("touchWidgetBorder", graphic, p.touchWidgetBorder, [p.touchWidgetBase])
        add("controlIslandSubtleStroke", graphic, p.controlIslandSubtleStroke, [p.controlIslandBackground])
        add("toggle on track / slider fill", graphic, p.accentPrimaryStrongFill, [p.popupBackground, p.panelBackground])
        add("toggle on thumb", graphic, p.accentOnPrimary.opacity(TaptionToggleMetrics.selectedThumbOpacity),
            [p.accentPrimaryStrongFill])
        add("toggle off thumb", graphic, p.primaryText, [p.subtleControlFill, p.popupBackground])
        add("accentPrimaryStroke(focus)", graphic, p.accentPrimaryStroke, [p.panelBackground, p.popupBackground, p.appBackground])
        let selectedRow = over(p.subtitleEditorSelectionFill, p.panelBackground)
        add("subtitleEditorSelectionStroke", graphic, p.subtitleEditorSelectionStroke,
            [p.panelBackground, selectedRow, p.toolbarBackground])
        add("selected time", text, p.selectedTimeText, [selectedRow, p.panelBackground])
        add("transport value", text, p.controlValueText, [p.controlIslandBackground, p.touchWidgetBase])
        add("preview caption", text, p.primaryText, [p.surfaceRecessed])
        add("preview gap", text, p.secondaryText, [p.surfaceRecessed])
        add("save title", text, p.primaryActionInk, [p.primaryActionFill])
        add("save fill", graphic, p.primaryActionFill, [p.popupBackground])
        add("segment inner edge", graphic, p.selectedSubtitleSegmentStroke,
            [over(p.selectedSubtitleSegmentFill, p.appBackground)])
        add("selectedSubtitleSegmentStroke", graphic, p.selectedSubtitleSegmentStroke, [p.appBackground, p.surfaceRecessed])
        add("selectedGapStroke", graphic, p.selectedGapStroke, [p.appBackground, p.surfaceRecessed])
        add("accentTrackpadTouchStroke", graphic, p.accentTrackpadTouchStroke, [p.touchWidgetBase])

        // SC 1.4.11 icon-only controls.
        add("bottomMenuIconDefault", graphic, p.bottomMenuIconDefault, [p.bottomMenuBackground])
        add("bottomMenuIconSelected", graphic, p.bottomMenuIconSelected, [p.bottomMenuBackground])
        add("bottomMenuIconProgress", graphic, p.bottomMenuIconProgress, [p.bottomMenuBackground])
        add("bottomMenuIconError", graphic, p.bottomMenuIconError, [p.bottomMenuBackground])
        let island = [p.controlIslandBackground]
        add("playbackJumpInk", graphic, p.playbackJumpInk, island)
        add("playbackStepInk", graphic, p.playbackStepInk, island)
        add("playbackAlignHereInk", graphic, p.playbackAlignHereInk, island)
        for target in [TimelineSliceEditTarget.clip, .subtitle] {
            add("playbackSliceInk(\(target))", graphic, p.playbackSliceInk(for: target), island)
            add("playbackEraseInk(\(target))", graphic, p.playbackEraseInk(for: target), island)
        }
        add("pencilNormalInk", graphic, p.pencilNormalInk, island)
        add("pencilEditInk", graphic, p.pencilEditInk, island)
        add("playbackPlayAccent", graphic, p.playbackPlayAccent, island)
        add("playbackStopAccent", graphic, p.playbackStopAccent, island)
        add("playbackPlayInk", graphic, p.playbackPlayInk, [p.playbackPlayAccent])
        add("playbackStopInk", graphic, p.playbackStopInk, [p.playbackStopAccent])
        add("timelineFitDurationAccent", graphic, p.timelineFitDurationAccent, island)
        for mode in PlaybackSearchMode.allCases {
            add("playbackSearchModeAccent(\(mode))", graphic, p.playbackSearchModeAccent(mode), island)
        }
        add("subtitleEditorCloseAccent", graphic, p.subtitleEditorCloseAccent, [p.panelBackground, p.popupBackground])
        let disc = over(p.popupBackground.opacity(0.92), p.panelBackground)
        add("subtitleEditorSilenceAddActive", graphic, p.subtitleEditorSilenceAddActive, [disc])
        add("subtitleEditorSilenceAddInactive", graphic, p.subtitleEditorSilenceAddInactive, [disc])
        add("timelineSilenceAddAccent", graphic, p.timelineSilenceAddAccent.opacity(0.92), [p.appBackground, p.surfaceRecessed])
        add("timelineSilenceAddInactiveAccent", graphic, p.timelineSilenceAddInactiveAccent.opacity(0.92),
            [p.appBackground, p.surfaceRecessed])
        let highlightedCard = over(p.selectedControlFill, p.cardBackground)
        add("highlighted project metadata", text, p.secondaryText, [highlightedCard])
        add("project group label", text, p.recentProjectGroupIcon, [p.cardBackground, highlightedCard])
        add("selection outline", graphic, p.accentPrimaryBorder,
            [highlightedCard, over(p.selectedControlFill, p.subtleControlFill)])
        add("recentProjectGroupIcon", graphic, p.recentProjectGroupIcon, [p.cardBackground])

        // SC 1.4.11 timeline graphics.
        let timeline = [p.appBackground, p.surfaceRecessed]
        add("waveformAccent", graphic, p.waveformAccent, timeline)
        add("playheadTailAccent", graphic, p.playheadTailAccent, timeline)
        add("playheadFrontKnobAccent", graphic, p.playheadFrontKnobAccent, timeline)
        add("playheadRearKnobAccent", graphic, p.playheadRearKnobAccent, timeline)
        add("boundaryArrowFill", graphic, p.boundaryArrowFill, timeline)
        add("boundaryArrowIdleFill", graphic, p.boundaryArrowIdleFill, timeline)
        for kind in [TimelineMarkerContentKind.unannotated, .chapter, .memo, .chapterAndMemo] {
            let flag = p.markerFlagAccent(for: kind)
            add("markerCount(\(kind))", text, EditorChromePalette.opaqueFillInk(on: flag), [flag])
            add("markerFlagAccent(\(kind))", graphic, p.markerFlagAccent(for: kind), timeline)
        }
        let canvas = [p.globalCanvasBackground]
        add("globalCanvasClipAccent", graphic, p.globalCanvasClipAccent, canvas)
        add("globalCanvasSubtitleAccent", graphic, p.globalCanvasSubtitleAccent, canvas)
        add("globalCanvasSilenceAccent", graphic, p.globalCanvasSilenceAccent, canvas)
        add("globalCanvasViewportAccent", graphic, p.globalCanvasViewportAccent, canvas)
        add("globalCanvasPlayheadAccent", graphic, p.globalCanvasPlayheadAccent, canvas)

        // Inactive (exempt) controls keep a readability floor.
        add("disabled text", inactiveFloor, p.primaryText.opacity(0.38), [p.panelBackground, p.popupBackground])
        add("bottomMenuIconDisabled", inactiveFloor, p.bottomMenuIconDisabled, [p.bottomMenuBackground])
        return pairs
    }

    @Test func editorSelectionAndNormalPlaybackFollowTheLocalAccent() throws {
        for (id, p) in try Self.palettes() {
            let selected = ContrastMath.composite(p.subtitleEditorSelectionFill, over: p.panelBackground)
            #expect(p.subtitleEditorSelectionStroke == p.accentPrimary, "\(id)")
            #expect(ContrastMath.ratio(of: p.subtitleEditorSelectionStroke, on: selected) >= 3, "\(id)")
            #expect(abs(ContrastMath.components(p.subtitleEditorSelectionFill).alpha - 0.10) < 0.001)
            let playback = p.playbackSearchModeAccent(.normal)
            if id == "neon-pulse-dark" || id == "electric-lime-dark" {
                #expect(playback != p.controlAccentA)
            } else {
                #expect(playback == p.controlAccentA, "\(id)")
            }
            #expect(ContrastMath.ratio(of: p.playbackPlayInk, on: playback) >= 3, "\(id)")
            #expect(ContrastMath.ratio(of: p.playbackStopInk, on: playback) >= 3, "\(id)")
        }
    }

    @Test func smallTextFallsBackOnlyWhenNecessaryAndCustomRolesSurvive() throws {
        var fallbackTimes = Set<String>()
        var fallbackValues = Set<String>()
        for (id, p) in try Self.palettes() {
            if p.selectedTimeText == p.primaryText { fallbackTimes.insert(id) }
            if p.controlValueText == p.controlIslandPrimaryText { fallbackValues.insert(id) }
        }
        #expect(fallbackValues == ["porcelain-arcade-light", "mint-ledger-light", "apricot-gallery-light"])
        #expect(fallbackTimes == fallbackValues.union(["forest-canopy-light", "moonlit-sea-split"]))
        let personal = try EditorThemeCustomPalette(baseThemeID: "blue", in: .bundled)
        let palette = EditorChromePalette(isWhiteModeEnabled: false, accentTheme: .custom, customTheme: personal)
        let blue = EditorThemePaletteCatalog.bundled.theme(id: "blue")
        #expect(palette.subtitleEditorSelectionStroke == blue.pairedColor(
            EditorThemeColorID.subtitleEditorSelectionStroke, onLightSurface: false
        ))
        #expect(palette.playbackPlayAccent == blue.pairedColor(
            EditorThemeColorID.timelinePlayFill, onLightSurface: false
        ))
    }

    @Test func everyShippedThemeRoleClearsItsWCAGBar() throws {
        var failures: [String] = []
        var measured = 0
        let palettes = try Self.palettes()
        #expect(palettes.count == 37)
        for (name, palette) in palettes {
            for pair in Self.pairs(palette) {
                measured += 1
                let ratio = ContrastMath.ratio(of: pair.foreground, on: pair.background)
                if ratio < pair.minimum {
                    failures.append("\(name).\(pair.role) \(ratio):1 < \(pair.minimum)")
                }
            }
        }
        #expect(measured > 37 * 100)
        #expect(failures.isEmpty, "\(failures.count) failures: \(failures.prefix(40))")
    }

    /// FEAT-001 (`THMPOL1104`): popup command rows and secondary popup buttons
    /// draw `popupBorder` at 0.65 over `popupBackground`. The hairline is the
    /// theme ink at a wash now, not the primary accent, so every built-in
    /// theme (and the custom seed) must keep it perceptible at the rendered
    /// strength and distinct from the accent that selection and the primary
    /// action keep. The waveform of the default theme is the one leaf this
    /// request recolored; it must still out-rank accent B on the panel.
    @Test func popupRowHairlineIsNeutralAndPerceptibleOnEveryTheme() throws {
        let decorativeFloor = 1.6
        var measured = 0
        for (name, palette) in try Self.palettes() {
            let rendered = ContrastMath.composite(palette.popupBorder.opacity(0.65), over: palette.popupBackground)
            let ratio = ContrastMath.ratio(of: rendered, on: palette.popupBackground)
            measured += 1
            #expect(ratio >= decorativeFloor, "\(name).popupRowHairline \(ratio):1")
            #expect(palette.popupBorder != palette.accentPrimaryBorder, "\(name) popup hairline is still the accent")
        }
        #expect(measured == 37)

        let gold = EditorChromePalette(isWhiteModeEnabled: false, accentTheme: .blue)
        let waveform = ContrastMath.ratio(of: gold.waveformAccent, on: gold.panelBackground)
        let accentB = ContrastMath.ratio(of: EditorAccentTheme.blue.accentB, on: gold.panelBackground)
        #expect(waveform > accentB)
        #expect(waveform >= Self.graphic)
    }

    /// Negative control: the same matrix must fail a deliberately broken
    /// palette, and the custom-palette render path must clamp it.
    @Test func matrixCatchesALowContrastCustomPaletteAndRenderingClampsIt() throws {
        let seed = try EditorThemeCustomPalette.factorySeed()
        var colors = seed.colors
        let panel = colors[EditorThemeColorID.surfacePanel] ?? "#141A28"
        colors[EditorThemeColorID.inkMuted] = panel
        colors[EditorThemeColorID.accentA + ".onDark"] = panel
        colors[EditorThemeColorID.timelineWaveform + ".onDark"] = panel
        let broken = try EditorThemeCustomPalette(
            baseThemeID: seed.baseThemeID,
            appearanceFamily: seed.appearanceFamily,
            splitArrangement: seed.splitArrangement,
            colors: colors
        )

        // The raw (persisted) resolution is what the user typed and fails.
        let raw = try broken.resolvedDefinition()
        let rawMuted = Color(editorThemeRGB: raw.rgb(EditorThemeColorID.inkMuted))
        let rawPanel = Color(editorThemeRGB: raw.rgb(EditorThemeColorID.surfacePanel))
        #expect(ContrastMath.ratio(of: rawMuted, on: rawPanel) < Self.text)
        #expect(!(try broken.contrastViolations()).isEmpty)

        // The rendered palette is clamped and clears the whole matrix.
        let cache = EditorCustomThemeDefinitionCache()
        let rendered = EditorChromePalette(
            isWhiteModeEnabled: false,
            accentTheme: .custom,
            customTheme: broken,
            customThemeDefinitionCache: cache
        )
        let failures = Self.pairs(rendered).filter {
            ContrastMath.ratio(of: $0.foreground, on: $0.background) < $0.minimum
        }.map(\.role)
        #expect(failures.isEmpty, "\(failures)")
        #expect(ContrastMath.ratio(of: rendered.mutedText, on: rendered.panelBackground) >= Self.text)
        #expect(ContrastMath.hexString(rendered.panelBackground) == panel)
        #expect(broken.colors[EditorThemeColorID.inkMuted] == panel)
    }

    @Test func splitControlWashesRiseOnlyAsFarAsTheirSurfaceNeeds() {
        for theme in EditorAccentTheme.splitThemes {
            let palette = EditorChromePalette(isWhiteModeEnabled: theme.prefersLightAppearance, accentTheme: theme)
            let muted = ContrastMath.components(palette.controlIslandMutedText).alpha
            let stroke = ContrastMath.components(palette.controlIslandSubtleStroke).alpha
            let border = ContrastMath.components(palette.touchWidgetBorder).alpha
            #expect(muted >= (theme.usesDarkTouchWidgetAppearance ? 0.42 : 0.52) - 0.001, "\(theme.rawValue)")
            #expect(stroke >= 0.18 - 0.001, "\(theme.rawValue)")
            #expect(border >= 0.48 - 0.001, "\(theme.rawValue)")
            // Hierarchy: muted text stays below the primary control ink.
            #expect(muted < 0.96, "\(theme.rawValue) muted wash collapsed onto primary")
            // The smallest-step property is pinned in the package suite
            // (`minimumOpacityKeepsTheAuthoredWashWhenItAlreadyPasses`).
        }
    }
}
