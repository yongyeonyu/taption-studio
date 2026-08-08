import Foundation
import SwiftUI
import Testing
import UIKit
@testable import Taption

/// Owner (build 35 device pass): "자막 세그먼트 하이라이트가 반반 마지막 테마의
/// 경우 구분이 잘 안됨." Owner (2026-08-05): the red that answered it clashed
/// with the app's error/destructive color and is replaced; Petronas Split's
/// 2.91:1 teal — reported and left open by the build-35 pass — is lifted at the
/// same time.
///
/// The 반반(Split) picker group is `EditorAccentTheme.splitThemes`. Two of the
/// six override the highlight, and the bar for an override is 3.5:1 on
/// every surface a selected block is seen against, not the bare 3:1 graphic
/// minimum. These tests pin both colors, the reason each was chosen (a MEASURED
/// hue separation, not a preference), and the untouched third palette.
@MainActor
struct EditorSubtitleSegmentHighlightTests {
    private static let graphicMinimum = 3.0

    /// Owner bar for a theme that has to override its highlight.
    private static let overrideMinimum = 3.5

    private static func palette(_ theme: EditorAccentTheme) -> EditorChromePalette {
        EditorChromePalette(
            isWhiteModeEnabled: theme.prefersLightAppearance,
            accentTheme: theme
        )
    }

    /// The three surfaces a selected subtitle block is actually seen against:
    /// the timeline panel it sits on, an unselected neighbour, and a gap.
    private static func segmentSurfaces(
        _ palette: EditorChromePalette
    ) -> (lane: Color, neighbour: Color, gap: Color) {
        let lane = palette.panelBackground
        return (
            lane: lane,
            neighbour: palette.inactiveSegmentFill,
            gap: ContrastMath.composite(palette.panelBackgroundAlt.opacity(0.56), over: lane)
        )
    }

    // MARK: - Scope: the two split themes whose lane is dark

    @Test func onlyTheTwoDarkLaneSplitThemesOverrideTheSubtitleSegmentHighlight() {
        // The settings picker renders `darkThemes`, `lightThemes`, then
        // `splitThemes` (EditorSettingsPopupView+Release).
        #expect(
            EditorAccentTheme.splitThemes == [
                .auroraContrast,
                .fluorescentSplit,
                .neonSplit,
                .monoContrast,
                .cobaltSplit,
                .watercolorSplit
            ]
        )

        let overriding = EditorAccentTheme.allCases.filter {
            $0.subtitleSegmentHighlightOverride != nil
        }
        #expect(overriding == [.monoContrast, .cobaltSplit])
        // Both are the reverse-split palettes: a DARK editor (and therefore a
        // dark timeline lane) under a light control island.
        for theme in overriding {
            #expect(theme.splitArrangement == .darkUpperLightLower)
        }

        // Every other theme keeps the accent stroke it shipped with.
        for theme in EditorAccentTheme.allCases where !overriding.contains(theme) {
            let palette = Self.palette(theme)
            #expect(
                palette.selectedSubtitleSegmentStroke == palette.accentPrimaryStroke,
                "\(theme.rawValue) subtitle highlight moved"
            )
        }
    }

    /// The override repaints the highlight only. `accentPrimary` still has to
    /// serve the light lower island, the popup borders and the filled controls.
    @Test func theOverrideDoesNotMoveTheThemeAccent() {
        let cobalt = Self.palette(.cobaltSplit)
        #expect(ContrastMath.hexString(cobalt.accentPrimary) == "#2B3A6B")
        #expect(ContrastMath.hexString(cobalt.accentPrimaryStroke) == "#2B3A6B")
        #expect(ContrastMath.hexString(cobalt.accentPrimaryBorder) == "#2B3A6B")
        #expect(ContrastMath.hexString(cobalt.selectedSubtitleSegmentStroke) == "#8AE04A")
        #expect(cobalt.selectedSubtitleSegmentStroke != cobalt.accentPrimaryStroke)

        let mono = Self.palette(.monoContrast)
        #expect(ContrastMath.hexString(mono.accentPrimary) == "#0F7A6E")
        #expect(ContrastMath.hexString(mono.accentPrimaryStroke) == "#0F7A6E")
        #expect(ContrastMath.hexString(mono.accentPrimaryBorder) == "#0F7A6E")
        #expect(ContrastMath.hexString(mono.selectedSubtitleSegmentStroke) == "#14A090")
        #expect(mono.selectedSubtitleSegmentStroke != mono.accentPrimaryStroke)
    }

    // MARK: - Why these two colors (measured, not preferred)

    /// Owner (2026-08-05): "빨강색이 에러 색과 겹친다". The replacement must be
    /// off the error family AND off everything else this theme paints in or
    /// over the lane — that separation is the whole reason for the color, so it
    /// is measured rather than asserted.
    @Test func theCobaltHighlightIsTheFarthestHueFromEveryOtherLaneColor() {
        let palette = Self.palette(.cobaltSplit)
        let highlight = palette.selectedSubtitleSegmentStroke

        // What it replaced sat on top of the error family.
        let previousRed = Color(red: 1.0, green: 55.0 / 255.0, blue: 84.0 / 255.0)
        #expect(ContrastMath.hueDistanceDegrees(previousRed, palette.destructiveAccent) < 10)

        // Every other color drawn in or over this theme's timeline lane.
        let laneColors: [(String, Color)] = [
            ("destructiveAccent", palette.destructiveAccent),
            ("markerUnannotatedAccent", palette.markerUnannotatedAccent),
            ("accentAlert", palette.accentAlert),
            ("accentWarning", palette.accentWarning),
            ("markerMemoAccent", palette.markerMemoAccent),
            ("clipEmphasisAccent", palette.clipEmphasisAccent),
            ("selectedGapStroke", palette.selectedGapStroke),
            ("markerChapterAndMemoAccent", palette.markerChapterAndMemoAccent),
            ("playheadRestingAccent", palette.playheadRestingAccent),
            ("infoAccentColor", palette.infoAccentColor),
            ("markerInformationAccent", palette.markerInformationAccent),
            ("waveformAccent", palette.waveformAccent),
            ("markerChapterAccent", palette.markerChapterAccent),
            ("accentPrimary", palette.accentPrimary),
            ("timingEditAccent", palette.timingEditAccent),
            ("menuSelectionAccent", palette.menuSelectionAccent),
            ("accentSecondary", palette.accentSecondary)
        ]
        var nearest = 360.0
        for (role, color) in laneColors {
            let gap = ContrastMath.hueDistanceDegrees(highlight, color)
            #expect(gap >= 40, "cobalt highlight is only \(gap)deg from \(role)")
            nearest = min(nearest, gap)
            #expect(
                highlight != color,
                "cobalt highlight collapsed onto \(role)"
            )
        }
        // 47deg is the maximum any hue can hold against this set (the widest
        // free arc is 47deg amber -> 143deg marker green).
        #expect(nearest > 47)

        // The two candidates that lose, kept as numbers rather than opinions:
        // the amber IS the selected-gap stroke, and the cyan IS the marker/info
        // accent.
        #expect(
            ContrastMath.hueDistanceDegrees(
                palette.clipEmphasisAccent,
                palette.selectedGapStroke
            ) < 1
        )
        #expect(ContrastMath.hexString(palette.infoAccentColor) == "#4FC8F0")
        #expect(
            ContrastMath.hueDistanceDegrees(
                palette.infoAccentColor,
                palette.markerInformationAccent
            ) < 1
        )
    }

    /// Petronas Split keeps its teal identity: same hue, same saturation, only
    /// the value lifted until the outline clears the bar.
    @Test func theMonoHighlightIsTheSameTealLiftedOffTheAccentValue() {
        let palette = Self.palette(.monoContrast)
        let highlight = palette.selectedSubtitleSegmentStroke
        let accentTeal = palette.accentPrimary

        let hueGap = ContrastMath.hueDistanceDegrees(highlight, accentTeal)
        #expect(hueGap < 1.0, "mono highlight is \(hueGap)deg off its own teal")

        func saturation(_ color: Color) -> Double {
            let c = ContrastMath.components(color)
            let high = max(c.red, c.green, c.blue)
            let low = min(c.red, c.green, c.blue)
            return high == 0 ? 0 : (high - low) / high
        }
        #expect(abs(saturation(highlight) - saturation(accentTeal)) < 0.01)

        // Value raised, not hue rotated.
        #expect(
            ContrastMath.components(highlight).green
                > ContrastMath.components(accentTeal).green
        )
        #expect(
            ContrastMath.relativeLuminance(highlight)
                > ContrastMath.relativeLuminance(accentTeal)
        )
    }

    // MARK: - The bar the owner set

    @Test func bothOverriddenHighlightsClearThreePointFiveOnEverySegmentSurface() {
        for theme in [EditorAccentTheme.cobaltSplit, .monoContrast] {
            let palette = Self.palette(theme)
            let surfaces = Self.segmentSurfaces(palette)
            let highlight = palette.selectedSubtitleSegmentStroke
            for (name, surface) in [
                ("lane", surfaces.lane),
                ("neighbour", surfaces.neighbour),
                ("gap", surfaces.gap)
            ] {
                let ratio = ContrastMath.ratio(of: highlight, on: surface)
                #expect(
                    ratio >= Self.overrideMinimum,
                    "\(theme.rawValue) highlight is \(ratio):1 on the \(name)"
                )
            }
        }

        // Pinned so a palette retune cannot quietly walk them back to the bar.
        //
        // The gap value is composited, so it is the one number that depends on
        // WHERE the rounding happens. `ContrastMath` composites in continuous
        // float space and rounds only the final ratio; an 8-bit-per-channel
        // composite of the same wash lands a hundredth or two away (8.37 /
        // 4.84). These pins are the ratios this suite's own math produces —
        // the same math every other pin here and in
        // `EditorChromePaletteWhiteModeContrastTests` uses.
        let cobalt = Self.palette(.cobaltSplit)
        let cobaltSurfaces = Self.segmentSurfaces(cobalt)
        #expect(ContrastMath.ratio(of: cobalt.selectedSubtitleSegmentStroke, on: cobaltSurfaces.lane) == 8.01)
        #expect(ContrastMath.ratio(of: cobalt.selectedSubtitleSegmentStroke, on: cobaltSurfaces.neighbour) == 8.72)
        #expect(ContrastMath.ratio(of: cobalt.selectedSubtitleSegmentStroke, on: cobaltSurfaces.gap) == 8.41)

        let mono = Self.palette(.monoContrast)
        let monoSurfaces = Self.segmentSurfaces(mono)
        #expect(ContrastMath.ratio(of: mono.selectedSubtitleSegmentStroke, on: monoSurfaces.lane) == 4.66)
        #expect(ContrastMath.ratio(of: mono.selectedSubtitleSegmentStroke, on: monoSurfaces.neighbour) == 4.96)
        #expect(ContrastMath.ratio(of: mono.selectedSubtitleSegmentStroke, on: monoSurfaces.gap) == 4.83)

        // What each replaced, measured rather than remembered.
        #expect(ContrastMath.ratio(of: cobalt.accentPrimaryStroke, on: cobaltSurfaces.lane) == 1.2)
        #expect(ContrastMath.ratio(of: cobalt.accentPrimaryStroke, on: cobaltSurfaces.neighbour) == 1.3)
        #expect(ContrastMath.ratio(of: mono.accentPrimaryStroke, on: monoSurfaces.lane) == 2.91)
        #expect(ContrastMath.ratio(of: mono.accentPrimaryStroke, on: monoSurfaces.neighbour) == 3.09)
    }

    /// The wash keeps its established weight (0.22 dark / 0.24 light); only the
    /// hue moved. Its composited value lands inside the range every other theme
    /// already uses, so segment layering is unchanged.
    @Test func theSelectedFillIsTheSameHighlightAtTheUnchangedWashWeight() {
        for theme in [EditorAccentTheme.cobaltSplit, .monoContrast] {
            let palette = Self.palette(theme)
            let fillComponents = ContrastMath.components(palette.selectedSubtitleSegmentFill)
            let strokeComponents = ContrastMath.components(palette.selectedSubtitleSegmentStroke)

            #expect(abs(fillComponents.alpha - 0.22) < 0.005)
            #expect(abs(fillComponents.red - strokeComponents.red) < 0.005)
            #expect(abs(fillComponents.green - strokeComponents.green) < 0.005)
            #expect(abs(fillComponents.blue - strokeComponents.blue) < 0.005)
        }

        let cobalt = Self.palette(.cobaltSplit)
        #expect(
            ContrastMath.hexString(
                ContrastMath.composite(
                    cobalt.selectedSubtitleSegmentFill,
                    over: Self.segmentSurfaces(cobalt).lane
                )
            ) == "#3F5745"
        )
        let mono = Self.palette(.monoContrast)
        #expect(
            ContrastMath.hexString(
                ContrastMath.composite(
                    mono.selectedSubtitleSegmentFill,
                    over: Self.segmentSurfaces(mono).lane
                )
            ) == "#204143"
        )

        // A selected subtitle block and a selected GAP stay two different
        // things in the same lane — the reason the amber lost.
        let selectedGap = ContrastMath.composite(
            cobalt.selectedGapFill,
            over: Self.segmentSurfaces(cobalt).lane
        )
        let selectedSubtitle = ContrastMath.composite(
            cobalt.selectedSubtitleSegmentFill,
            over: Self.segmentSurfaces(cobalt).lane
        )
        #expect(ContrastMath.hueDistanceDegrees(selectedGap, selectedSubtitle) > 40)
    }

    /// The build-35 pass reported Petronas Split at 2.91:1 and left it for the
    /// owner; the 2026-08-05 instruction closed that question ("구분되게 올려,
    /// 틸 정체성은 유지"). Gold Split still needs nothing — it draws its
    /// timeline on a light editor. Both facts stay measured.
    @Test func theThirdSplitThemeIsMeasuredAndStillNeedsNoOverride() {
        let aurora = Self.palette(.auroraContrast)
        let auroraSurfaces = Self.segmentSurfaces(aurora)
        #expect(ContrastMath.ratio(of: aurora.selectedSubtitleSegmentStroke, on: auroraSurfaces.lane) == 5.33)
        #expect(ContrastMath.ratio(of: aurora.selectedSubtitleSegmentStroke, on: auroraSurfaces.neighbour) == 4.54)
        #expect(
            ContrastMath.ratio(of: aurora.selectedSubtitleSegmentStroke, on: auroraSurfaces.gap)
                >= Self.graphicMinimum
        )
        #expect(EditorAccentTheme.auroraContrast.subtitleSegmentHighlightOverride == nil)

        // The resolved (formerly open) gap: 2.91:1 -> 4.66:1 on the same lane.
        let mono = Self.palette(.monoContrast)
        let monoSurfaces = Self.segmentSurfaces(mono)
        #expect(ContrastMath.ratio(of: mono.accentPrimaryStroke, on: monoSurfaces.lane) == 2.91)
        #expect(
            ContrastMath.ratio(of: mono.selectedSubtitleSegmentStroke, on: monoSurfaces.lane)
                > ContrastMath.ratio(of: mono.accentPrimaryStroke, on: monoSurfaces.lane)
        )
    }

    /// Every non-split theme already cleared the bar; the override must not be
    /// needed anywhere else.
    @Test func everyNonSplitThemeAlreadyClearsTheBarWithItsShippedAccent() {
        for theme in EditorAccentTheme.allCases where theme.appearanceFamily != .split {
            let palette = Self.palette(theme)
            let surfaces = Self.segmentSurfaces(palette)
            for (name, surface) in [
                ("lane", surfaces.lane),
                ("neighbour", surfaces.neighbour),
                ("gap", surfaces.gap)
            ] {
                let ratio = ContrastMath.ratio(
                    of: palette.selectedSubtitleSegmentStroke,
                    on: surface
                )
                #expect(
                    ratio >= Self.graphicMinimum,
                    "\(theme.rawValue) selected-segment stroke is \(ratio):1 on the \(name)"
                )
            }
        }
    }

    // MARK: - Every renderer of a selected segment reads the one token

    @Test func allThreeSelectedSegmentRenderersReadTheHighlightToken() throws {
        // 1. The style resolver that drives the chrome overlay and the retained
        //    vector nodes.
        let resolver = try Self.sourceFile("Taption/UI/Release/SegmentTimelineChromeLayers.swift")
        #expect(resolver.contains("? palette.selectedSubtitleSegmentStroke"))
        #expect(!resolver.contains("palette.accentPrimaryStroke"))

        // 2. The interactive block's own canvas chrome.
        let block = try Self.sourceFile("Taption/UI/Release/SegmentTimelineBlockView.swift")
        #expect(block.contains(
            "editorInterfaceSettings.palette.selectedSubtitleSegmentStroke"
        ))
        #expect(!block.contains("editorInterfaceSettings.palette.accentPrimaryStroke"))

        // 3. The retained GPU/vector layer config.
        let track = try Self.sourceFile("Taption/UI/Release/SubtitleFrameTrackView.swift")
        #expect(track.contains(
            "editorInterfaceSettings.palette.selectedSubtitleSegmentStroke"
        ))
        #expect(!track.contains("editorInterfaceSettings.palette.accentPrimaryStroke"))
    }

    // MARK: - Helpers

    private static func sourceFile(_ relativePath: String) throws -> String {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let iosRoot = testFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }
}
