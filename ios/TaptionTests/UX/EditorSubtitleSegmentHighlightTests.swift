import Foundation
import SwiftUI
import TaptionThemeKit
import Testing
@testable import Taption

/// Selected subtitle segments use the same semantic red role in the same
/// location for every theme. Theme-specific overrides remain forbidden.
@MainActor
struct EditorSubtitleSegmentHighlightTests {
    private static let graphicMinimum = 3.0

    private static func palette(_ theme: EditorAccentTheme) -> EditorChromePalette {
        EditorChromePalette(
            isWhiteModeEnabled: theme.prefersLightAppearance,
            accentTheme: theme
        )
    }

    @Test func allSplitThemesRemainInStablePickerOrder() {
        #expect(
            EditorAccentTheme.splitThemes == [
                .auroraContrast,
                .fluorescentSplit,
                .neonSplit,
                .monoContrast,
                .cobaltSplit,
                .watercolorSplit,
                .pastelSkySplit
            ]
        )
    }

    @Test func everyThemeUsesItsSelectedSubtitleItem() {
        for theme in EditorAccentTheme.allCases {
            let palette = Self.palette(theme)
            let definition = EditorThemePaletteCatalog.bundled.theme(id: theme.rawValue)
            #expect(theme.subtitleSegmentHighlightOverride == nil)
            #expect(palette.selectedSubtitleSegmentStroke == definition.pairedColor(
                EditorThemeColorID.timelineSubtitleSelectionStroke,
                onLightSurface: theme.prefersLightAppearance
            ))

            let fill = ContrastMath.components(palette.selectedSubtitleSegmentFill)
            let stroke = ContrastMath.components(palette.selectedSubtitleSegmentStroke)
            let expectedAlpha = theme.prefersLightAppearance ? 0.24 : 0.22
            #expect(abs(fill.alpha - expectedAlpha) < 0.005)
            #expect(abs(fill.red - stroke.red) < 0.005)
            #expect(abs(fill.green - stroke.green) < 0.005)
            #expect(abs(fill.blue - stroke.blue) < 0.005)
        }
    }

    @Test func selectedSubtitleStrokeClearsTheGraphicBarOnEveryPanel() {
        for theme in EditorAccentTheme.allCases {
            let palette = Self.palette(theme)
            let ratio = ContrastMath.ratio(
                of: palette.selectedSubtitleSegmentStroke,
                on: palette.panelBackground
            )
            #expect(
                ratio >= Self.graphicMinimum,
                "\(theme.rawValue) selected subtitle stroke is \(ratio):1"
            )
        }
    }

    @Test func allThreeSelectedSegmentRenderersReadTheHighlightToken() throws {
        let resolver = try Self.sourceFile("Taption/UI/Release/SegmentTimelineChromeLayers.swift")
        #expect(resolver.contains("? palette.selectedSubtitleSegmentStroke"))
        #expect(!resolver.contains("palette.accentPrimaryStroke"))

        let block = try Self.sourceFile("Taption/UI/Release/SegmentTimelineBlockView.swift")
        #expect(block.contains(
            "editorInterfaceSettings.palette.selectedSubtitleSegmentStroke"
        ))
        #expect(!block.contains("editorInterfaceSettings.palette.accentPrimaryStroke"))

        let track = try Self.sourceFile("Taption/UI/Release/SubtitleFrameTrackView.swift")
        #expect(track.contains(
            "editorInterfaceSettings.palette.selectedSubtitleSegmentStroke"
        ))
        #expect(!track.contains("editorInterfaceSettings.palette.accentPrimaryStroke"))
    }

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
