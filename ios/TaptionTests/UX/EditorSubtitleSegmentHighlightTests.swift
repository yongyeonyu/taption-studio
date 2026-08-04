import Foundation
import SwiftUI
import Testing
import UIKit
@testable import Taption

/// Owner (build 35 device pass): "자막 세그먼트 하이라이트가 반반 마지막 테마의
/// 경우 구분이 잘 안됨. 빨강색으로 하이라이트 하자."
///
/// The 반반(Split) picker group is `EditorAccentTheme.splitThemes`; its LAST
/// entry is Bull Split (`cobaltSplit`). That palette's `accentPrimary` is the
/// deep navy #2B3A6B, chosen so it can carry a white label on the theme's LIGHT
/// lower island — and the timeline lane lives on the theme's DARK upper editor,
/// where the same navy left a selected subtitle block at 1.20:1 against the
/// lane. These tests pin the red that replaces it, keep the change to that one
/// theme, and keep the measurement of the other two split palettes visible
/// instead of assumed.
@MainActor
struct EditorSubtitleSegmentHighlightTests {
    private static let graphicMinimum = 3.0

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

    // MARK: - Scope: exactly one theme, and it is the picker's last split entry

    @Test func onlyTheLastSplitThemeOverridesTheSubtitleSegmentHighlight() {
        // The settings picker renders `darkThemes`, `lightThemes`, then
        // `splitThemes` (EditorSettingsPopupView+Release), so "반반 마지막" is
        // the last element of that third group.
        #expect(EditorAccentTheme.splitThemes == [.auroraContrast, .monoContrast, .cobaltSplit])
        #expect(EditorAccentTheme.splitThemes.last == .cobaltSplit)

        let overriding = EditorAccentTheme.allCases.filter {
            $0.subtitleSegmentHighlightOverride != nil
        }
        #expect(overriding == [.cobaltSplit])

        // Every other theme keeps the accent stroke it shipped with.
        for theme in EditorAccentTheme.allCases where theme != .cobaltSplit {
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
        let palette = Self.palette(.cobaltSplit)
        #expect(ContrastMath.hexString(palette.accentPrimary) == "#2B3A6B")
        #expect(ContrastMath.hexString(palette.accentPrimaryStroke) == "#2B3A6B")
        #expect(ContrastMath.hexString(palette.accentPrimaryBorder) == "#2B3A6B")
        #expect(ContrastMath.hexString(palette.selectedSubtitleSegmentStroke) == "#FF3754")
        #expect(palette.selectedSubtitleSegmentStroke != palette.accentPrimaryStroke)
    }

    /// Not an invented red: it is this palette's own bull-red selection
    /// (#E0304A) with the value raised for a dark surface. Same hue, same
    /// saturation.
    @Test func theRedComesFromThisThemesOwnSelectionRedFamily() {
        let palette = Self.palette(.cobaltSplit)
        let highlight = palette.selectedSubtitleSegmentStroke
        let selectionRed = palette.menuSelectionAccent
        #expect(ContrastMath.hexString(selectionRed) == "#E0304A")

        let hueGap = ContrastMath.hueDistanceDegrees(highlight, selectionRed)
        #expect(hueGap < 1.0, "highlight is \(hueGap)deg off the theme's selection red")

        func saturation(_ color: Color) -> Double {
            let c = ContrastMath.components(color)
            let high = max(c.red, c.green, c.blue)
            let low = min(c.red, c.green, c.blue)
            return high == 0 ? 0 : (high - low) / high
        }
        #expect(abs(saturation(highlight) - saturation(selectionRed)) < 0.01)

        // Value raised, not hue rotated.
        let highlightComponents = ContrastMath.components(highlight)
        let selectionComponents = ContrastMath.components(selectionRed)
        #expect(highlightComponents.red > selectionComponents.red)
        #expect(
            ContrastMath.relativeLuminance(highlight)
                > ContrastMath.relativeLuminance(selectionRed)
        )
    }

    // MARK: - The bar the owner set

    @Test func theLastSplitThemeHighlightClearsThreeToOneOnEverySegmentSurface() {
        let palette = Self.palette(.cobaltSplit)
        let surfaces = Self.segmentSurfaces(palette)
        let highlight = palette.selectedSubtitleSegmentStroke

        let lane = ContrastMath.ratio(of: highlight, on: surfaces.lane)
        let neighbour = ContrastMath.ratio(of: highlight, on: surfaces.neighbour)
        let gap = ContrastMath.ratio(of: highlight, on: surfaces.gap)

        #expect(lane >= Self.graphicMinimum, "cobalt-split highlight is \(lane):1 on the lane")
        #expect(
            neighbour >= Self.graphicMinimum,
            "cobalt-split highlight is \(neighbour):1 on an unselected segment"
        )
        #expect(gap >= Self.graphicMinimum, "cobalt-split highlight is \(gap):1 on a gap")

        // Pinned so a palette retune cannot quietly walk them back to the bar.
        // Lane and neighbour are opaque-on-opaque and therefore exact; the gap
        // is an alpha composite (measured 3.86:1) and is held to the bar only.
        #expect(lane == 3.7)
        #expect(neighbour == 4.02)

        // What it replaced, measured rather than remembered.
        let previous = palette.accentPrimaryStroke
        #expect(ContrastMath.ratio(of: previous, on: surfaces.lane) == 1.2)
        #expect(ContrastMath.ratio(of: previous, on: surfaces.neighbour) == 1.3)
    }

    /// The wash keeps its established weight (0.22 dark / 0.24 light); only the
    /// hue moved. Its composited value lands inside the range every other theme
    /// already uses, so segment layering is unchanged.
    @Test func theSelectedFillIsTheSameRedAtTheUnchangedWashWeight() {
        let palette = Self.palette(.cobaltSplit)
        let surfaces = Self.segmentSurfaces(palette)
        let fillComponents = ContrastMath.components(palette.selectedSubtitleSegmentFill)
        let strokeComponents = ContrastMath.components(palette.selectedSubtitleSegmentStroke)

        #expect(abs(fillComponents.alpha - 0.22) < 0.005)
        #expect(abs(fillComponents.red - strokeComponents.red) < 0.005)
        #expect(abs(fillComponents.green - strokeComponents.green) < 0.005)
        #expect(abs(fillComponents.blue - strokeComponents.blue) < 0.005)

        let composited = ContrastMath.composite(
            palette.selectedSubtitleSegmentFill,
            over: surfaces.lane
        )
        #expect(ContrastMath.hexString(composited) == "#593247")
    }

    /// Owner instruction: "unless another split theme measurably fails the same
    /// 3:1 bar — if one does, report it, don't silently change it."
    ///
    /// One does. Petronas Split's teal `accentPrimary` (#0F7A6E) is 2.91:1
    /// against its graphite timeline panel — below the bar, and left untouched
    /// pending the owner's decision. Gold Split draws its timeline on a light
    /// editor and clears the bar comfortably. This test exists to keep both
    /// facts visible rather than to hide the gap.
    @Test func theOtherTwoSplitThemesAreMeasuredNotAssumed() {
        let aurora = Self.palette(.auroraContrast)
        let auroraSurfaces = Self.segmentSurfaces(aurora)
        #expect(ContrastMath.ratio(of: aurora.selectedSubtitleSegmentStroke, on: auroraSurfaces.lane) == 5.33)
        #expect(ContrastMath.ratio(of: aurora.selectedSubtitleSegmentStroke, on: auroraSurfaces.neighbour) == 4.54)
        #expect(
            ContrastMath.ratio(of: aurora.selectedSubtitleSegmentStroke, on: auroraSurfaces.gap)
                >= Self.graphicMinimum
        )

        let mono = Self.palette(.monoContrast)
        let monoSurfaces = Self.segmentSurfaces(mono)
        let monoLane = ContrastMath.ratio(of: mono.selectedSubtitleSegmentStroke, on: monoSurfaces.lane)
        // KNOWN GAP, reported to the owner and deliberately NOT changed here.
        #expect(monoLane == 2.91)
        #expect(monoLane < Self.graphicMinimum)
        #expect(ContrastMath.ratio(of: mono.selectedSubtitleSegmentStroke, on: monoSurfaces.neighbour) == 3.09)
        #expect(EditorAccentTheme.monoContrast.subtitleSegmentHighlightOverride == nil)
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
