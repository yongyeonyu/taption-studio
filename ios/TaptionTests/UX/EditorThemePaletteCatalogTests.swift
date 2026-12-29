import Foundation
import SwiftUI
import TaptionThemeKit
import Testing
@testable import Taption

@MainActor
struct EditorThemePaletteCatalogTests {
    private static let catalog = EditorThemePaletteCatalog.bundled

    @Test func catalogCoversEveryPersistedThemeWithIdenticalGroupedItemIDs() {
        #expect(Self.catalog.schemaVersion == 2)
        #expect(Self.catalog.colorGroupOrder == EditorThemeColorGroupID.ordered)
        #expect(Self.catalog.themes.map(\.id) == EditorAccentTheme.allCases.map(\.rawValue))
        #expect(Self.catalog.themes.count == 36)
        #expect(EditorThemeColorID.requiredThemeIDs.count == 116)
        #expect(Set(Self.catalog.roleBindings.keys) == EditorThemeRoleID.required)

        for theme in Self.catalog.themes {
            #expect(Set(theme.colorGroups.keys) == EditorThemeColorGroupID.required)
            #expect(Set(theme.colors.keys) == EditorThemeColorID.requiredThemeIDs)
            #expect(theme.colors.count == 116)
        }
    }

    @Test func genericRolesStaySmallWhileEveryConcreteItemOwnsAStableLeaf() {
        let bindings = Self.catalog.roleBindings
        #expect(bindings.count == 8)
        #expect(bindings[EditorThemeRoleID.selection] == EditorThemeColorID.accentA)
        #expect(bindings[EditorThemeRoleID.timelineEmphasis] == EditorThemeColorID.accentA)
        #expect(bindings[EditorThemeRoleID.timelineEdit] == EditorThemeColorID.accentA)
        #expect(bindings[EditorThemeRoleID.information] == EditorThemeColorID.accentB)
        #expect(bindings[EditorThemeRoleID.secondaryAction] == EditorThemeColorID.accentB)
        #expect(bindings[EditorThemeRoleID.transportModeNormal] == EditorThemeColorID.timelinePlayFill)
        #expect(bindings[EditorThemeRoleID.transportModePrecise] == EditorThemeColorID.stateWarning)
        #expect(bindings[EditorThemeRoleID.transportModeFast] == EditorThemeColorID.stateDestructive)
        #expect(Self.catalog.stateRules.disabledOpacity == 0.38)
        #expect(EditorThemeColorID.pairedThemeBases.count == 52)

        let independentlyEditableSelectionAndTransportItems: Set<String> = [
            EditorThemeColorID.subtitleEditorSilenceAddActive,
            EditorThemeColorID.subtitleEditorSilenceAddInactive,
            EditorThemeColorID.subtitleEditorClose,
            EditorThemeColorID.subtitleEditorSelectionFill,
            EditorThemeColorID.subtitleEditorSelectionStroke,
            EditorThemeColorID.timelineSubtitleSelectionFill,
            EditorThemeColorID.timelineSubtitleSelectionStroke,
            EditorThemeColorID.timelineSilenceSelectionFill,
            EditorThemeColorID.timelineSilenceSelectionStroke,
            EditorThemeColorID.timelineSilenceAdd,
            EditorThemeColorID.timelineSilenceAddInactive,
            EditorThemeColorID.timelineFitDuration,
            EditorThemeColorID.timelineJumpInk,
            EditorThemeColorID.timelineStepInk,
            EditorThemeColorID.timelineSliceClipInk,
            EditorThemeColorID.timelineSliceSubtitleInk,
            EditorThemeColorID.timelineEraseClipInk,
            EditorThemeColorID.timelineEraseSubtitleInk,
            EditorThemeColorID.timelineAlignHereInk,
            EditorThemeColorID.timelinePlayFill,
            EditorThemeColorID.timelinePauseFill,
            EditorThemeColorID.timelineEditActive,
            EditorThemeColorID.timelineEditInactive,
            EditorThemeColorID.boundaryArrowSelected,
            EditorThemeColorID.boundaryDiamondSelected,
            EditorThemeColorID.boundaryMoving,
            EditorThemeColorID.playheadFrontKnob,
            EditorThemeColorID.globalCanvasClipSegment,
            EditorThemeColorID.globalCanvasSubtitleSegment,
            EditorThemeColorID.globalCanvasSilenceSegment,
            EditorThemeColorID.videoCanvasClose
        ]
        #expect(independentlyEditableSelectionAndTransportItems.count == 31)
    }

    @Test func playbackSearchModesUseTheSameThemeFamiliesAcrossEveryRenderer() {
        for theme in EditorAccentTheme.allCases {
            let palette = Self.palette(theme)
            let colors = PlaybackSearchMode.allCases.map {
                palette.playbackSearchModeAccent($0)
            }
            #expect(Set(colors).count == 3, "\(theme.rawValue) mode colors collapsed")
            for color in colors {
                #expect(
                    ContrastMath.ratio(of: color, on: palette.touchWidgetBase) >= 3,
                    "\(theme.rawValue) mode color is not visible"
                )
            }
        }
    }

    @Test func queueFilenameColorsResolveOnTheActualControlSurface() {
        for theme in EditorAccentTheme.allCases {
            let palette = Self.palette(theme)
            let definition = Self.catalog.theme(id: theme.rawValue)
            let onLightSurface = theme.appearanceFamily == .split
                ? !theme.usesDarkTouchWidgetAppearance
                : theme.prefersLightAppearance
            for (id, ink) in [
                (EditorThemeColorID.stateQueueFilenameCompleted, palette.queueCompletedFilename),
                (EditorThemeColorID.stateQueueFilenameFailed, palette.queueFailedFilename),
                (EditorThemeColorID.stateQueueFilenameNoSpeech, palette.queueNoSpeechFilename)
            ] {
                #expect(ink == definition.pairedColor(id, onLightSurface: onLightSurface))
                #expect(
                    ContrastMath.ratio(of: ink, on: palette.controlIslandBackground) >= 4.5,
                    "\(theme.rawValue).\(id) is unreadable on its queue row"
                )
            }
        }
    }

    @Test func recentGroupIconHonorsTheWarmThemeWithoutChangingIndividualAccent() {
        for theme in EditorAccentTheme.allCases {
            let palette = Self.palette(theme)
            let definition = Self.catalog.theme(id: theme.rawValue)
            let expected = definition.pairedColor(
                EditorThemeColorID.stateProjectGroupIcon,
                onLightSurface: theme.prefersLightAppearance
            )
            let groupInk = LowBlueChromeContract.themes.contains(theme) ? palette.accentPrimary : expected
            #expect(palette.recentProjectGroupIcon == groupInk)
            #expect(ContrastMath.ratio(
                of: palette.recentProjectGroupIcon,
                on: palette.cardBackground
            ) >= 4.5)
            #expect(ContrastMath.ratio(
                of: palette.recentProjectGroupIcon,
                on: palette.surfaceRecessed
            ) >= 4.5)
        }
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
            "electric-lime-dark": ["#08743E", "#006B5F", "#39FF88", "#5CFFD9"],
            "neon-pulse-dark": ["#006D7A", "#6230A3", "#00E5FF", "#B98AFF"],
            "pastel-mono-light": ["#414141", "#5A5A5A", "#414141", "#5A5A5A"],
            "hanji-warm-light": ["#7D5629", "#5D6B45", "#C59A62", "#A7BC82"],
            "forest-canopy-light": ["#2C6E49", "#7A5F17", "#68BA7F", "#D8B853"],
            "moonlit-sea-split": ["#1D6D89", "#5A4A8C", "#7DD3FC", "#C4B5FD"],
            "pastel-sky-split": ["#A8412C", "#3E677A", "#FFC5AB", "#C2EAF4"],
            "desert-sun-split": ["#8A3E18", "#4F652A", "#F08A4B", "#B6D46A"],
            "velvet-signal-dark": ["#B64F2F", "#227A6D", "#DC7349", "#78C9B9"],
            "copper-nocturne-dark": ["#2D6C88", "#557C2B", "#6CA6C1", "#A8C77B"],
            "evergreen-cinema-dark": ["#B63757", "#376F8B", "#ED6D8B", "#7AAFC7"],
            "porcelain-arcade-light": ["#297A73", "#925E14", "#6CC8BE", "#F0C86D"],
            "mint-ledger-light": ["#B65036", "#51733E", "#F09577", "#A7D08F"],
            "apricot-gallery-light": ["#B05035", "#8C4F7D", "#ED9B7E", "#C28BB7"],
            "midnight-mosaic-split": ["#A44B2D", "#76549B", "#EB815A", "#B59AD9"],
            "eclipse-garden-split": ["#49528C", "#963E59", "#8D98D9", "#DE7F96"],
            "graphite-lagoon-split": ["#A64F27", "#5B3D72", "#ED8957", "#B598CF"]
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
            let palette = Self.palette(theme)
            for (role, color) in [
                ("A", theme.accentA),
                ("B", theme.accentB),
                ("subtitle selection", palette.selectedSubtitleSegmentStroke),
                ("silence add", palette.timelineSilenceAddAccent),
                ("waveform", palette.waveformAccent)
            ] {
                let ratio = ContrastMath.ratio(of: color, on: palette.panelBackground)
                #expect(ratio >= 3, "\(theme.rawValue).\(role) is \(ratio):1 on upper panel")
            }

            if theme.appearanceFamily == .split {
                for (role, color) in [
                    ("lower A", palette.controlAccentA),
                    ("lower B", palette.controlAccentB),
                    ("fit duration", palette.timelineFitDurationAccent),
                    ("play", palette.playbackPlayAccent),
                    ("edit", palette.pencilEditInk)
                ] {
                    let ratio = ContrastMath.ratio(of: color, on: palette.touchWidgetBase)
                    #expect(ratio >= 3, "\(theme.rawValue).\(role) is \(ratio):1")
                }
            }
        }
    }

    @Test func currentEqualValuesRemainSeparateAndWaveformStaysMoreProminent() {
        for theme in EditorAccentTheme.allCases {
            let palette = Self.palette(theme)
            let definition = Self.catalog.theme(id: theme.rawValue)
            let upperIsLight = theme.prefersLightAppearance
            let lowerIsLight = theme.appearanceFamily == .split
                ? !theme.usesDarkTouchWidgetAppearance
                : upperIsLight

            #expect(palette.selectedSubtitleSegmentStroke != palette.selectedGapStroke)
            #expect(palette.timelineSilenceAddAccent == definition.pairedColor(
                EditorThemeColorID.timelineSilenceAdd,
                onLightSurface: upperIsLight
            ))
            #expect(palette.timelineSilenceAddInactiveAccent == definition.pairedColor(
                EditorThemeColorID.timelineSilenceAddInactive,
                onLightSurface: upperIsLight
            ))
            #expect(
                palette.timelineSilenceAddInactiveAccent
                    != palette.timelineSilenceAddAccent
            )
            let playFill: Color
            switch theme {
            case .electricLimeDark:
                playFill = Color(red: 51.0 / 255, green: 214.0 / 255, blue: 115.0 / 255)
            case .neonPulseDark:
                playFill = Color(red: 4.0 / 255, green: 191.0 / 255, blue: 217.0 / 255)
            default:
                playFill = definition.pairedColor(EditorThemeColorID.accentA, onLightSurface: lowerIsLight)
            }
            #expect(palette.playbackPlayAccent == playFill)
            #expect(palette.playbackStopAccent == playFill)
            #expect(palette.playbackJumpInk == definition.pairedColor(
                EditorThemeColorID.timelineJumpInk,
                onLightSurface: lowerIsLight
            ))
            #expect(palette.playbackStepInk == definition.pairedColor(
                EditorThemeColorID.timelineStepInk,
                onLightSurface: lowerIsLight
            ))
            #expect(palette.playbackSliceInk(for: .clip) == definition.pairedColor(
                EditorThemeColorID.timelineSliceClipInk,
                onLightSurface: lowerIsLight
            ))
            #expect(palette.playbackSliceInk(for: .subtitle) == definition.pairedColor(
                EditorThemeColorID.timelineSliceSubtitleInk,
                onLightSurface: lowerIsLight
            ))
            #expect(palette.playbackEraseInk(for: .clip) == definition.pairedColor(
                EditorThemeColorID.timelineEraseClipInk,
                onLightSurface: lowerIsLight
            ))
            #expect(palette.playbackEraseInk(for: .subtitle) == definition.pairedColor(
                EditorThemeColorID.timelineEraseSubtitleInk,
                onLightSurface: lowerIsLight
            ))
            #expect(palette.playbackAlignHereInk == definition.pairedColor(
                EditorThemeColorID.timelineAlignHereInk,
                onLightSurface: lowerIsLight
            ))
            #expect(palette.pencilEditInk == definition.pairedColor(
                EditorThemeColorID.timelineEditActive,
                onLightSurface: lowerIsLight
            ))

            let waveformRatio = ContrastMath.ratio(
                of: palette.waveformAccent,
                on: palette.panelBackground
            )
            let formerBRatio = ContrastMath.ratio(
                of: theme.accentB,
                on: palette.panelBackground
            )
            #expect(
                waveformRatio > formerBRatio,
                "\(theme.rawValue) waveform was not made more prominent"
            )

            let suffix = upperIsLight ? "onLight" : "onDark"
            let app = definition.rgb(EditorThemeColorID.surfaceApp)
            let tail = definition.rgb("\(EditorThemeColorID.playheadTail).\(suffix)")
            #expect(Int(app.red) + Int(tail.red) == 255)
            #expect(Int(app.green) + Int(tail.green) == 255)
            #expect(Int(app.blue) + Int(tail.blue) == 255)
            #expect(palette.playheadTailAccent == palette.playheadRearKnobAccent)
        }
    }

    @Test func changingOneJSONItemChangesOnlyThatPaletteItem() throws {
        let data = try Data(contentsOf: Self.sourceFileURL(
            "Packages/TaptionThemeKit/Sources/TaptionThemeKit/Resources/editor-theme-palettes.json"
        ))
        let root = try #require(
            try JSONSerialization.jsonObject(
                with: data,
                options: [.mutableContainers]
            ) as? NSMutableDictionary
        )
        let themes = try #require(root["themes"] as? NSMutableArray)
        let blue = try #require(themes.firstObject as? NSMutableDictionary)
        let groups = try #require(blue["colorGroups"] as? NSMutableDictionary)
        let timeline = try #require(groups["timeline"] as? NSMutableDictionary)
        let fitDuration = try #require(timeline["fitDuration"] as? NSMutableDictionary)
        fitDuration["onDark"] = "#D946EF"

        let mutated = try EditorThemePaletteCatalog.decode(
            JSONSerialization.data(withJSONObject: root)
        )
        let beforeDefinition = Self.catalog.theme(id: "blue")
        let afterDefinition = mutated.theme(id: "blue")
        let changedKeys = Set(beforeDefinition.colors.keys.filter {
            beforeDefinition.colors[$0] != afterDefinition.colors[$0]
        })
        #expect(changedKeys == ["timeline.fitDuration.onDark"])

        let before = Self.palette(.blue)
        let after = EditorChromePalette(
            isWhiteModeEnabled: false,
            accentTheme: .blue,
            themeCatalog: mutated
        )
        #expect(after.timelineFitDurationAccent != before.timelineFitDurationAccent)
        #expect(after.playbackPlayAccent == before.playbackPlayAccent)
        #expect(after.playbackStopAccent == before.playbackStopAccent)
        #expect(after.pencilEditInk == before.pencilEditInk)
        #expect(after.timelineSilenceAddAccent == before.timelineSilenceAddAccent)
    }

    @Test func injectedCatalogDrivesEveryPaletteColorPath() throws {
        let data = try Data(contentsOf: Self.sourceFileURL(
            "Packages/TaptionThemeKit/Sources/TaptionThemeKit/Resources/editor-theme-palettes.json"
        ))
        let root = try #require(
            try JSONSerialization.jsonObject(
                with: data,
                options: [.mutableContainers]
            ) as? NSMutableDictionary
        )
        let themes = try #require(root["themes"] as? NSMutableArray)
        let blue = try #require(themes.firstObject as? NSMutableDictionary)
        let groups = try #require(blue["colorGroups"] as? NSMutableDictionary)

        let surface = try #require(groups["surface"] as? NSMutableDictionary)
        surface["panel"] = "#010203"

        let accent = try #require(groups["accent"] as? NSMutableDictionary)
        let accentA = try #require(accent["a"] as? NSMutableDictionary)
        accentA["onDark"] = "#123456"

        let state = try #require(groups["state"] as? NSMutableDictionary)
        let warning = try #require(state["warning"] as? NSMutableDictionary)
        warning["onDark"] = "#22C55E"

        let playhead = try #require(groups["playhead"] as? NSMutableDictionary)
        let tail = try #require(playhead["tail"] as? NSMutableDictionary)
        tail["onDark"] = "#06B6D4"

        let mutated = try EditorThemePaletteCatalog.decode(
            JSONSerialization.data(withJSONObject: root)
        )
        let before = Self.palette(.blue)
        let after = EditorChromePalette(
            isWhiteModeEnabled: false,
            accentTheme: .blue,
            themeCatalog: mutated
        )

        #expect(after.panelBackground != before.panelBackground)
        #expect(after.accentPrimary != before.accentPrimary)
        #expect(after.accentSecondary == before.accentSecondary)
        #expect(after.clipEmphasisAccent != before.clipEmphasisAccent)
        #expect(after.menuSelectionAccent != before.menuSelectionAccent)
        #expect(after.timingEditAccent != before.timingEditAccent)
        #expect(after.controlAccentA != before.controlAccentA)
        #expect(after.controlAccentB == before.controlAccentB)
        #expect(after.accentWarning != before.accentWarning)
        #expect(after.playheadRestingAccent != before.playheadRestingAccent)
        #expect(after.playheadMovingAccent != before.playheadMovingAccent)
        #expect(after.accentOnPrimary != before.accentOnPrimary)
    }

    @Test func newThemeContractsStayExact() throws {
        let blueprint = Self.catalog.theme(id: "blueprint-dark")
        #expect(blueprint.colors[EditorThemeColorID.surfaceApp] == "#0D1826")
        #expect(blueprint.colors[EditorThemeColorID.surfaceTouchWidget] == "#0D1A2A")

        let mono = Self.catalog.theme(id: "pastel-mono-light")
        var grayscaleIDs = EditorThemeColorID.singleThemeIDs
        for base in [
            EditorThemeColorID.accentSignature,
            EditorThemeColorID.accentA,
            EditorThemeColorID.accentB,
            EditorThemeColorID.timelineWaveform,
            EditorThemeColorID.boundaryArrowIdle,
            EditorThemeColorID.boundaryDiamondIdle,
            EditorThemeColorID.boundaryMergePreview,
            EditorThemeColorID.playheadTail,
            EditorThemeColorID.playheadRearKnob,
            EditorThemeColorID.globalCanvasClipSegment,
            EditorThemeColorID.globalCanvasSubtitleSegment,
            EditorThemeColorID.globalCanvasSilenceSegment,
            EditorThemeColorID.stateWarning,
            EditorThemeColorID.stateSuccess
        ] {
            grayscaleIDs.insert("\(base).onLight")
            grayscaleIDs.insert("\(base).onDark")
        }
        for id in grayscaleIDs {
            let hex = try #require(mono.colors[id])
            let rgb = try EditorThemeRGB(hex: hex)
            #expect(rgb.red == rgb.green && rgb.green == rgb.blue, "\(id) is not grayscale")
            #expect(hex != "#000000")
            #expect(hex != "#FFFFFF")
        }

        let sky = Self.catalog.theme(id: "pastel-sky-split")
        #expect(sky.splitArrangement == "lightUpperDarkLower")
        #expect(sky.colors[EditorThemeColorID.surfaceTouchWidget] == "#145F87")
        #expect(sky.colors[EditorThemeColorID.surfaceApp] == "#E9F4F8")
    }

    @Test func splitCanvasUsesItsExplicitBackgroundAndOwnSegmentItems() throws {
        let source = try Self.sourceFile("Taption/UI/Release/SubtitleGlobalCanvasView.swift")
        #expect(source.contains("palette.globalCanvasBackground"))
        #expect(source.contains("palette.globalCanvasClipAccent"))
        #expect(source.contains("palette.globalCanvasSubtitleAccent"))
        #expect(source.contains("palette.globalCanvasSilenceAccent"))
        #expect(source.contains("with: .color(canvasBackground)"))
        #expect(!source.contains("linearGradient"))

        for theme in EditorAccentTheme.allCases {
            let palette = Self.palette(theme)
            let definition = Self.catalog.theme(id: theme.rawValue)
            let canvasIsLight = Self.catalog.globalCanvasUsesLightSurface(
                themeID: theme.rawValue
            )
            #expect(palette.globalCanvasBackground == definition.color(
                EditorThemeColorID.globalCanvasBackground
            ))
            #expect(palette.globalCanvasClipAccent == definition.pairedColor(
                EditorThemeColorID.globalCanvasClipSegment,
                onLightSurface: canvasIsLight
            ))
            #expect(palette.globalCanvasSubtitleAccent == definition.pairedColor(
                EditorThemeColorID.globalCanvasSubtitleSegment,
                onLightSurface: canvasIsLight
            ))
            #expect(palette.globalCanvasSilenceAccent == definition.pairedColor(
                EditorThemeColorID.globalCanvasSilenceSegment,
                onLightSurface: canvasIsLight
            ))
            #expect(palette.globalCanvasClipAccent != palette.globalCanvasSubtitleAccent)
            #expect(palette.globalCanvasSubtitleAccent != palette.globalCanvasSilenceAccent)
            #expect(palette.globalCanvasClipAccent != palette.globalCanvasSilenceAccent)
            #expect(
                ContrastMath.ratio(
                    of: palette.globalCanvasClipAccent,
                    on: palette.globalCanvasBackground
                ) >= 3
            )
            #expect(
                ContrastMath.ratio(
                    of: palette.globalCanvasSubtitleAccent,
                    on: palette.globalCanvasBackground
                ) >= 3
            )
            #expect(
                ContrastMath.ratio(
                    of: palette.globalCanvasSilenceAccent,
                    on: palette.globalCanvasBackground
                ) >= 3
            )
            for (role, accent, alpha) in [
                ("clip", palette.globalCanvasClipAccent, 0.50),
                ("subtitle", palette.globalCanvasSubtitleAccent, canvasIsLight ? 0.72 : 0.76),
                ("silence", palette.globalCanvasSilenceAccent, canvasIsLight ? 0.52 : 0.62)
            ] {
                let renderedStroke = ContrastMath.composite(
                    accent.opacity(alpha),
                    over: palette.globalCanvasBackground
                )
                #expect(
                    ContrastMath.ratio(
                        of: renderedStroke,
                        on: palette.globalCanvasBackground
                    ) >= 1.6,
                    "\(theme.rawValue) rendered \(role) stroke disappears"
                )
            }
            guard theme.appearanceFamily == .split else { continue }

            let lowerIsLight = !theme.usesDarkTouchWidgetAppearance
            #expect(palette.globalCanvasBackground != palette.surfaceRecessed)
            #expect(palette.globalCanvasBackground != palette.touchWidgetBase)

            let canvasLuminance = ContrastMath.relativeLuminance(
                palette.globalCanvasBackground
            )
            let touchLuminance = ContrastMath.relativeLuminance(
                palette.touchWidgetBase
            )
            if lowerIsLight {
                #expect(canvasLuminance < touchLuminance)
                #expect(canvasLuminance > 0.5)
            } else {
                #expect(canvasLuminance > touchLuminance)
                #expect(canvasLuminance < 0.5)
            }
        }
    }

    @Test func globalNavigationAndHelpChromeClearsEveryThemeSurface() {
        for theme in EditorAccentTheme.allCases {
            let palette = Self.palette(theme)
            #expect(
                ContrastMath.ratio(
                    of: palette.globalCanvasViewportAccent,
                    on: palette.globalCanvasBackground
                ) >= 3
            )
            #expect(
                ContrastMath.ratio(
                    of: palette.globalCanvasPlayheadAccent,
                    on: palette.globalCanvasBackground
                ) >= 3
            )
        }
    }

    @Test func settingsSegmentsRoundOnlyTheirOuterCorners() throws {
        let source = try Self.sourceFile(
            "Taption/UI/Release/SettingsRelease/EditorSettingsPopupComponents.swift"
        )
        #expect(source.contains("HStack(spacing: 0)"))
        #expect(source.contains("UnevenRoundedRectangle("))
        #expect(source.contains("topLeadingRadius: index == 0 ? radius : 0"))
        #expect(source.contains("bottomLeadingRadius: index == 0 ? radius : 0"))
        #expect(source.contains("bottomTrailingRadius: index == options.count - 1 ? radius : 0"))
        #expect(source.contains("topTrailingRadius: index == options.count - 1 ? radius : 0"))
    }

    @Test func markedControlsReadTheirOwnPaletteItems() throws {
        let timeline = try Self.sourceFile("Taption/UI/Release/VideoTimelinePanels.swift")
        #expect(timeline.contains(
            "accentColor: editorInterfaceSettings.palette.timelineFitDurationAccent"
        ))
        #expect(timeline.contains(
            "accentColor: editorInterfaceSettings.palette.controlAccentB"
        ))

        let landscape = try Self.sourceFile(
            "Taption/UI/Release/TimelineLandscapeEditingFrameControls.swift"
        )
        #expect(landscape.contains(
            "accentColor: editorInterfaceSettings.palette.timelineFitDurationAccent"
        ))
        #expect(landscape.contains(
            "accentColor: editorInterfaceSettings.palette.controlAccentB"
        ))

        let transport = try Self.sourceFile(
            "Taption/UI/Common/SharedEditorBottomMenuTransportViews.swift"
        )
        #expect(transport.contains("palette.playbackSearchModeAccent("))
        #expect(transport.contains("palette.playbackPlayInk"))
        #expect(transport.contains("palette.playbackStopInk"))
        #expect(transport.contains("palette.playbackJumpInk"))
        #expect(transport.contains("palette.playbackStepInk"))
        #expect(transport.contains("palette.playbackSliceInk"))
        #expect(transport.contains("palette.playbackEraseInk"))
        #expect(transport.contains("palette.playbackAlignHereInk"))

        let subtitleEditor = try Self.sourceFile(
            "Taption/UI/Release/SubtitleEditorRowComponents.swift"
        )
        #expect(subtitleEditor.contains("palette.subtitleEditorSilenceAddActive"))
        #expect(subtitleEditor.contains("palette.subtitleEditorSilenceAddInactive"))
        #expect(subtitleEditor.contains("palette.subtitleEditorCloseAccent"))

        let playhead = try Self.sourceFile(
            "Taption/UI/Release/TimelinePlayheadView.swift"
        )
        #expect(playhead.contains("palette.playheadFrontKnobAccent"))
        #expect(playhead.contains("palette.playheadRearKnobAccent"))
        #expect(playhead.contains(".fill(frontKnobAccent)"))
        #expect(playhead.contains(".fill(rearKnobAccent)"))
        #expect(!playhead.contains("usesFastSearchComplement"))

        let closeIndicator = try Self.sourceFile(
            "Taption/UI/Release/VideoPlayerPanelOverlays.swift"
        )
        #expect(closeIndicator.contains("palette.subtitleEditorCloseAccent"))
        #expect(closeIndicator.contains("palette.videoCanvasCloseAccent"))

        // Context-help `?` badges were retired. Their deleted popup must not be
        // treated as a palette consumer; the remaining question-mark controls
        // are settings info buttons and use the shared settings accent path.
        let helpPopupURL = Self.sourceFileURL(
            "Taption/UI/Release/Components/Help/ContextHelpPopupView.swift"
        )
        #expect(!FileManager.default.fileExists(atPath: helpPopupURL.path))
    }

    private static func palette(_ theme: EditorAccentTheme) -> EditorChromePalette {
        EditorChromePalette(
            isWhiteModeEnabled: theme.prefersLightAppearance,
            accentTheme: theme
        )
    }

    private static func sourceFile(_ relativePath: String) throws -> String {
        try String(contentsOf: sourceFileURL(relativePath), encoding: .utf8)
    }

    private static func sourceFileURL(_ relativePath: String) -> URL {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let iosRoot = testFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return iosRoot.appendingPathComponent(relativePath)
    }
}
