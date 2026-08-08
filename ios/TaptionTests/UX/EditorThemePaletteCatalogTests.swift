import Foundation
import Testing
@testable import Taption

@MainActor
struct EditorThemePaletteCatalogTests {
    private static let catalog = EditorThemePaletteCatalog.bundled

    @Test func catalogCoversEveryPersistedThemeWithIdenticalColorIDs() {
        #expect(Self.catalog.schemaVersion == 1)
        #expect(Self.catalog.themes.map(\.id) == EditorAccentTheme.allCases.map(\.rawValue))
        #expect(Self.catalog.themes.count == 21)
        #expect(Set(Self.catalog.roleBindings.keys) == EditorThemeRoleID.required)
        for theme in Self.catalog.themes {
            #expect(Set(theme.colors.keys) == EditorThemeColorID.requiredThemeIDs)
        }
    }

    @Test func everyScreenRoleKeepsTheSameABOrWhiteMeaning() {
        #expect(Self.catalog.roleBindings == [
            EditorThemeRoleID.selection: EditorThemeColorID.accentA,
            EditorThemeRoleID.timelineEmphasis: EditorThemeColorID.accentA,
            EditorThemeRoleID.timelineEdit: EditorThemeColorID.accentA,
            EditorThemeRoleID.timelineWaveform: EditorThemeColorID.accentB,
            EditorThemeRoleID.information: EditorThemeColorID.accentB,
            EditorThemeRoleID.secondaryAction: EditorThemeColorID.accentB,
            EditorThemeRoleID.globalCanvasSubtitle: EditorThemeColorID.accentA,
            EditorThemeRoleID.globalCanvasSilence: EditorThemeColorID.segmentWhite
        ])
        #expect(Self.catalog.stateRules.disabledOpacity == 0.38)
    }

    @Test func approvedThemePairsStayPinned() {
        let expected: [String: [String]] = [
            "blue": ["#EFD778", "#C8CFD6", "#EFD778", "#C8CFD6"],
            "orange": ["#54C7EA", "#FF9A3D", "#54C7EA", "#FF9A3D"],
            "green": ["#C080FF", "#FF69B4", "#C080FF", "#FF69B4"],
            "yellow": ["#FFC964", "#8C9EF5", "#FFC964", "#8C9EF5"],
            "violet-noir": ["#FF8A3D", "#C8D0D6", "#FF8A3D", "#C8D0D6"],
            "arctic-blue": ["#0E6B63", "#7A5B00", "#0E6B63", "#7A5B00"],
            "rose-paper": ["#4338CA", "#A90F73", "#4338CA", "#A90F73"],
            "sage-studio": ["#A51F70", "#176B50", "#A51F70", "#176B50"],
            "warm-sand": ["#765800", "#98182D", "#765800", "#98182D"],
            "lavender-fog": ["#765800", "#9F2D5B", "#765800", "#9F2D5B"],
            "aurora-contrast": ["#6D28D9", "#765700", "#C084FC", "#F0C75E"],
            "fluorescent-split": ["#9D176E", "#3F5E14", "#FF65B7", "#C8FF6A"],
            "neon-split": ["#006A70", "#A61B6B", "#48E2E0", "#FF6FB5"],
            "mono-contrast": ["#A5343F", "#59636A", "#FF7C84", "#D5DBDE"],
            "cobalt-split": ["#765900", "#9B1830", "#FFC906", "#FF8D9D"],
            "watercolor-split": ["#9B4B3C", "#426C7A", "#F0A38C", "#B0D2DC"],
            "amber-shield-light": ["#40561E", "#923428", "#40561E", "#923428"],
            "amber-shield-dark": ["#F1B84B", "#D8CFC0", "#F1B84B", "#D8CFC0"],
            "blueprint-dark": ["#FFB35C", "#78C9F5", "#FFB35C", "#78C9F5"],
            "pastel-mono-light": ["#414141", "#5A5A5A", "#414141", "#5A5A5A"],
            "pastel-sky-split": ["#A8412C", "#3E677A", "#FFC5AB", "#C2EAF4"]
        ]

        for theme in Self.catalog.themes {
            let actual = [
                theme.colors["accent.a.onLight"],
                theme.colors["accent.b.onLight"],
                theme.colors["accent.a.onDark"],
                theme.colors["accent.b.onDark"]
            ].compactMap { $0 }
            #expect(actual == expected[theme.id], "\(theme.id) A/B pair changed")
        }
    }

    @Test func allFunctionalPairsClearTheGraphicContrastBar() {
        for theme in EditorAccentTheme.allCases {
            let palette = EditorChromePalette(
                isWhiteModeEnabled: theme.prefersLightAppearance,
                accentTheme: theme
            )
            for (role, color) in [
                ("A", theme.accentA),
                ("B", theme.accentB)
            ] {
                let ratio = ContrastMath.ratio(of: color, on: palette.panelBackground)
                #expect(ratio >= 3, "\(theme.rawValue).\(role) is \(ratio):1 on upper panel")
            }

            if theme.appearanceFamily == .split {
                for (role, color) in [
                    ("lower A", palette.controlAccentA),
                    ("lower B", palette.controlAccentB)
                ] {
                    let ratio = ContrastMath.ratio(of: color, on: palette.touchWidgetBase)
                    #expect(ratio >= 3, "\(theme.rawValue).\(role) is \(ratio):1")
                }
            }

            #expect(palette.playbackPlayAccent == palette.controlAccentB)
            #expect(palette.pencilNormalInk == palette.controlAccentB)
            #expect(palette.pencilEditInk == palette.controlAccentA)
        }
    }

    @Test func newThemeContractsStayExact() throws {
        let blueprint = Self.catalog.theme(id: "blueprint-dark")
        #expect(blueprint.colors[EditorThemeColorID.surfaceApp] == "#0D1826")
        #expect(blueprint.colors[EditorThemeColorID.surfaceTouchWidget] == "#0D1A2A")

        let mono = Self.catalog.theme(id: "pastel-mono-light")
        for hex in mono.colors.values {
            let rgb = try EditorThemeRGB(hex: hex)
            #expect(rgb.red == rgb.green && rgb.green == rgb.blue)
            #expect(hex != "#000000")
            #expect(hex != "#FFFFFF")
        }

        let sky = Self.catalog.theme(id: "pastel-sky-split")
        #expect(sky.splitArrangement == "lightUpperDarkLower")
        #expect(sky.colors[EditorThemeColorID.surfaceTouchWidget] == "#145F87")
        #expect(sky.colors[EditorThemeColorID.surfaceApp] == "#E9F4F8")
    }

    @Test func splitCanvasIsFlatAndSegmentLanesUseAAndWarmWhite() throws {
        let source = try Self.sourceFile("Taption/UI/Release/SubtitleGlobalCanvasView.swift")
        #expect(source.contains("palette.globalCanvasBackground"))
        #expect(source.contains("palette.globalCanvasSubtitleAccent"))
        #expect(source.contains("palette.globalCanvasSilenceAccent"))
        #expect(source.contains("with: .color(canvasBackground)"))
        #expect(!source.contains("linearGradient"))

        for theme in EditorAccentTheme.splitThemes {
            let palette = EditorChromePalette(
                isWhiteModeEnabled: theme.prefersLightAppearance,
                accentTheme: theme
            )
            #expect(palette.globalCanvasSubtitleAccent == theme.accentA)
            #expect(palette.globalCanvasSilenceAccent == theme.globalCanvasWhiteSegment)
            #expect(palette.globalCanvasBackground != palette.surfaceRecessed)
            #expect(palette.globalCanvasBackground != palette.touchWidgetBase)
        }
    }

    @Test func settingsSegmentsRoundOnlyTheirOuterCorners() throws {
        let source = try Self.sourceFile(
            "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+Common.swift"
        )
        #expect(source.contains("HStack(spacing: 0)"))
        #expect(source.contains("UnevenRoundedRectangle("))
        #expect(source.contains("topLeadingRadius: index == 0 ? radius : 0"))
        #expect(source.contains("bottomLeadingRadius: index == 0 ? radius : 0"))
        #expect(source.contains("bottomTrailingRadius: index == options.count - 1 ? radius : 0"))
        #expect(source.contains("topTrailingRadius: index == options.count - 1 ? radius : 0"))
    }

    @Test func markedControlsUseAAndBAtTheSameLocations() throws {
        let timeline = try Self.sourceFile("Taption/UI/Release/VideoTimelinePanels.swift")
        #expect(timeline.contains(
            "accentColor: editorInterfaceSettings.palette.controlAccentA"
        ))
        #expect(timeline.contains(
            "accentColor: editorInterfaceSettings.palette.controlAccentB"
        ))

        let landscape = try Self.sourceFile(
            "Taption/UI/Release/TimelineLandscapeEditingFrameControls.swift"
        )
        #expect(landscape.contains(
            "accentColor: editorInterfaceSettings.palette.controlAccentA"
        ))
        #expect(landscape.contains(
            "accentColor: editorInterfaceSettings.palette.controlAccentB"
        ))

        let help = try Self.sourceFile(
            "Taption/UI/Release/Components/Help/ContextHelpPopupView.swift"
        )
        #expect(help.contains("palette.controlAccentB : palette.infoAccentColor"))
        #expect(help.contains(".foregroundStyle(badgeAccent)"))
        #expect(help.contains("Circle().stroke(badgeAccent, lineWidth: 1)"))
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
