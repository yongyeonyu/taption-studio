import Testing
import SwiftUI
import UIKit
import TaptionThemeKit
@testable import Taption

/// Semantic editor palettes. These fence the wiring
/// (settings → palette), Codable persistence + legacy default, and that each
/// theme actually drives a distinct primary accent.
@MainActor
struct EditorAccentThemePaletteTests {
    @Test func customThemeDefinitionCacheResolvesEachPaletteOnce() throws {
        let cache = EditorCustomThemeDefinitionCache()
        let first = try EditorThemeCustomPalette.factorySeed()

        let firstPalette = EditorChromePalette(
            isWhiteModeEnabled: false,
            accentTheme: .custom,
            customTheme: first,
            customThemeDefinitionCache: cache
        )
        _ = EditorChromePalette(
            isWhiteModeEnabled: false,
            accentTheme: .custom,
            customTheme: first,
            customThemeDefinitionCache: cache
        )
        #expect(cache.resolutionCount == 1)
        let selectionColorID = try #require(
            EditorThemePaletteCatalog.bundled.roleBindings[EditorThemeRoleID.selection]
        )
        #expect(
            firstPalette.accentPrimary
                == (try first.resolvedDefinition()).pairedColor(
                    selectionColorID,
                    onLightSurface: false
                )
        )

        var changedColors = first.colors
        changedColors[EditorThemeColorID.accentSignature + ".onDark"] = "#123456"
        let changed = try EditorThemeCustomPalette(
            baseThemeID: first.baseThemeID,
            appearanceFamily: first.appearanceFamily,
            splitArrangement: first.splitArrangement,
            colors: changedColors
        )
        _ = EditorChromePalette(
            isWhiteModeEnabled: false,
            accentTheme: .custom,
            customTheme: changed,
            customThemeDefinitionCache: cache
        )
        #expect(cache.resolutionCount == 2)
    }

    @Test func runtimePublishesOneResolvedCustomDefinitionForStaticColorReads() throws {
        let custom = try EditorThemeCustomPalette.factorySeed()
        EditorAccentThemeRuntime.update(theme: .custom, customPalette: custom)
        defer { EditorAccentThemeRuntime.update(theme: .blue, customPalette: nil) }

        let first = EditorAccentThemeRuntime.currentSnapshot
        let second = EditorAccentThemeRuntime.currentSnapshot
        #expect(first.customDefinition != nil)
        #expect(first.customDefinition == second.customDefinition)
        let palette = EditorChromePalette(
            isWhiteModeEnabled: false,
            accentTheme: .custom,
            customTheme: custom
        )
        #expect(palette.accentPrimary == palette.accentPrimary)
    }

    @Test func thirtySixEditorPalettesInStableMigrationSafeOrder() {
        #expect(
            EditorAccentTheme.allCases == [
                .blue, .orange, .green, .yellow, .violetNoir,
                .arcticBlue, .rosePaper, .sageStudio, .warmSand, .lavenderFog,
                .auroraContrast, .fluorescentSplit, .neonSplit,
                .monoContrast, .cobaltSplit, .watercolorSplit,
                .amberShieldLight, .amberShieldDark,
                .blueprintDark, .electricLimeDark, .neonPulseDark,
                .pastelMonoLight, .hanjiWarmLight, .forestCanopyLight,
                .moonlitSeaSplit, .pastelSkySplit, .desertSunSplit,
                .velvetSignalDark, .copperNocturneDark, .evergreenCinemaDark,
                .porcelainArcadeLight, .mintLedgerLight, .apricotGalleryLight,
                .midnightMosaicSplit, .eclipseGardenSplit, .graphiteLagoonSplit
            ]
        )
        #expect(EditorAccentTheme.allCases.count == 36)
        #expect(Array(EditorAccentTheme.allCases.prefix(4)).map(\.rawValue) == ["blue", "orange", "green", "yellow"])
        #expect(EditorAccentTheme.darkThemes.count == 12)
        #expect(EditorAccentTheme.lightThemes.count == 12)
        #expect(EditorAccentTheme.splitThemes.count == 12)
    }

    @Test func palettesIncludeFixedContrastAndLowBlueChoices() {
        let darkThemesAreDark = [EditorAccentTheme.blue, .orange, .green, .yellow, .violetNoir]
            .allSatisfy { !$0.prefersLightAppearance }
        let lightThemesAreLight = [EditorAccentTheme.arcticBlue, .rosePaper, .sageStudio, .warmSand, .lavenderFog]
            .allSatisfy { $0.prefersLightAppearance }
        #expect(darkThemesAreDark)
        #expect(lightThemesAreLight)
        #expect(EditorAccentTheme.auroraContrast.prefersLightAppearance)
        #expect(!EditorAccentTheme.monoContrast.prefersLightAppearance)
        #expect([EditorAccentTheme.blue, .orange, .green, .yellow, .violetNoir].allSatisfy { $0.appearanceFamily == .dark })
        #expect([EditorAccentTheme.arcticBlue, .rosePaper, .sageStudio, .warmSand, .lavenderFog].allSatisfy { $0.appearanceFamily == .light })
        #expect(EditorAccentTheme.splitThemes.allSatisfy { $0.appearanceFamily == .split })
        #expect(EditorAccentTheme.splitThemes.filter(\.usesDarkTouchWidgetAppearance).count == 6)
        #expect(EditorAccentTheme.splitThemes.filter { !$0.usesDarkTouchWidgetAppearance }.count == 6)
        #expect(EditorAccentTheme.amberShieldLight.prefersLightAppearance)
        #expect(EditorAccentTheme.amberShieldLight.appearanceFamily == .light)
        #expect(!EditorAccentTheme.amberShieldDark.prefersLightAppearance)
        #expect(EditorAccentTheme.amberShieldDark.appearanceFamily == .dark)
        #expect(EditorAccentTheme.blueprintDark.appearanceFamily == .dark)
        #expect(EditorAccentTheme.pastelMonoLight.appearanceFamily == .light)
        #expect(EditorAccentTheme.pastelSkySplit.appearanceFamily == .split)
        #expect(EditorAccentTheme.pastelSkySplit.usesDarkTouchWidgetAppearance)
        #expect(EditorAccentTheme.electricLimeDark.appearanceFamily == .dark)
        #expect(EditorAccentTheme.neonPulseDark.appearanceFamily == .dark)
        #expect(EditorAccentTheme.hanjiWarmLight.appearanceFamily == .light)
        #expect(EditorAccentTheme.forestCanopyLight.appearanceFamily == .light)
        #expect(EditorAccentTheme.moonlitSeaSplit.usesDarkTouchWidgetAppearance)
        #expect(EditorAccentTheme.desertSunSplit.usesDarkTouchWidgetAppearance)
    }

    @Test func finalWhiteModeChoicesKeepOneWarmWhiteHierarchy() {
        // The raw enum order is persisted.  The visual warm-white hierarchy is
        // explicitly named instead of being inferred from a color literal, so
        // a future palette tweak cannot silently reorder the owner-facing menu.
        //
        // Owner ("화이트 모드 별로 단계별 적용"): the ramp now spans ALL SIX
        // light-mode choices in picker order, rank 1 nearest pure white.
        #expect(EditorAccentTheme.arcticBlue.warmWhiteSurfaceRank == 1)
        #expect(EditorAccentTheme.rosePaper.warmWhiteSurfaceRank == 2)
        #expect(EditorAccentTheme.sageStudio.warmWhiteSurfaceRank == 3)
        #expect(EditorAccentTheme.warmSand.warmWhiteSurfaceRank == 4)
        #expect(EditorAccentTheme.lavenderFog.warmWhiteSurfaceRank == 5)
        #expect(EditorAccentTheme.amberShieldLight.warmWhiteSurfaceRank == 6)
        #expect(EditorAccentTheme.amberShieldDark.warmWhiteSurfaceRank == nil)
        #expect(EditorAccentTheme.blue.warmWhiteSurfaceRank == nil)
        #expect(EditorAccentTheme.monoContrast.warmWhiteSurfaceRank == nil)

        // The declared rank must be the menu order, not a second opinion about
        // it: the light group is rendered straight from `lightThemes`.
        #expect(
            EditorAccentTheme.lightThemes.compactMap(\.warmWhiteSurfaceRank) == [1, 2, 3, 4, 5, 6]
        )
    }

    /// Owner: "화이트 테마에서 화이트 색상을 퓨어 화이트 말고 웜 화이트로 …
    /// 첫번째는 퓨어화이트에 가까우면 6번째는 웜화이트에 가깝게".
    ///
    /// Pinned as a measured ramp rather than as six literals: every surface
    /// slot of every white mode must lose blue and gain red-over-blue warmth
    /// monotonically as the picker order advances. A retune is free to move any
    /// single value; it is not free to break the ordering the owner sees.
    @Test func whiteModeSurfacesWarmMonotonicallyInPickerOrder() {
        let ordered = EditorAccentTheme.lightThemes.filter { $0.warmWhiteSurfaceRank != nil }
        #expect(ordered.count == 6)
        #expect(
            ordered == [.arcticBlue, .rosePaper, .sageStudio, .warmSand, .lavenderFog, .amberShieldLight]
        )

        let palettes = ordered.map {
            EditorChromePalette(isWhiteModeEnabled: true, accentTheme: $0)
        }
        let slots: [(String, (EditorChromePalette) -> Color)] = [
            ("appBackground", \.appBackground),
            ("panelBackground", \.panelBackground),
            ("popupBackground", \.popupBackground),
            ("toolbarBackground", \.toolbarBackground),
            ("topMenuBarBackground", \.topMenuBarBackground),
            ("surfaceRecessed", \.surfaceRecessed),
            ("touchWidgetBase", \.touchWidgetBase),
            ("scrollSurface", { $0.scrollSurface(replacingDark: .clear) })
        ]

        for (slot, resolve) in slots {
            let channels = palettes.map { ContrastMath.components(resolve($0)) }
            for index in 1..<channels.count {
                let previous = channels[index - 1]
                let current = channels[index]
                #expect(
                    current.blue < previous.blue,
                    "\(slot): \(ordered[index].rawValue) is not less blue than \(ordered[index - 1].rawValue)"
                )
                #expect(
                    (current.red - current.blue) > (previous.red - previous.blue),
                    "\(slot): \(ordered[index].rawValue) is not warmer than \(ordered[index - 1].rawValue)"
                )
            }
            // Not one of these whites may be THE white (owner rule for the
            // whole theme batch), and none may go cool.
            for (theme, channel) in zip(ordered, channels) {
                #expect(
                    !(channel.red >= 0.999 && channel.green >= 0.999 && channel.blue >= 0.999),
                    "\(theme.rawValue).\(slot) is pure white"
                )
                #expect(channel.blue < channel.red, "\(theme.rawValue).\(slot) is cool")
            }
        }

        // The two endpoints have to be recognisably different kinds of white:
        // rank 1 a near-neutral bright paper, rank 6 an unmistakable warm one.
        let first = ContrastMath.components(palettes[0].panelBackground)
        let last = ContrastMath.components(palettes[5].panelBackground)
        #expect(first.red - first.blue < 0.02, "rank 1 panel is not near-neutral")
        #expect(ContrastMath.relativeLuminance(palettes[0].panelBackground) > 0.94)
        #expect(last.red - last.blue > 0.12, "rank 6 panel is not clearly warm white")
    }

    @Test func defaultAccentThemeIsBlue() {
        #expect(EditorInterfaceSettings().accentTheme == .blue)
    }

    @Test func updatingAccentThemeSelectsIt() {
        for theme in EditorAccentTheme.allCases {
            let settings = EditorInterfaceSettings().updatingAccentTheme(theme)
            #expect(settings.accentTheme == theme)
        }
    }

    @Test func paletteCarriesSelectedAccentTheme() {
        for theme in EditorAccentTheme.allCases {
            let palette = EditorInterfaceSettings().updatingAccentTheme(theme).palette
            #expect(palette.accentTheme == theme)
        }
    }

    @Test func eachThemeUsesTheSameABRoleLocations() {
        for theme in EditorAccentTheme.allCases {
            let palette = EditorInterfaceSettings().updatingAccentTheme(theme).palette
            #expect(palette.accentPrimary == theme.accentA)
            #expect(palette.menuSelectionAccent == theme.accentA)
            #expect(palette.timingEditAccent == theme.accentA)
            #expect(palette.clipEmphasisAccent == theme.accentA)
            #expect(palette.waveformAccent == theme.waveformEmphasis)
            #expect(palette.infoAccentColor == theme.accentB)
            #expect(theme.accentA != theme.accentB)
        }
    }

    @Test func eachThemeDrivesAWholePaletteInsteadOfOnlyTheSelectionColor() {
        let palettes = EditorAccentTheme.allCases.map {
            EditorInterfaceSettings().updatingAccentTheme($0).palette
        }
        let signatures = palettes.map { palette in
            [
                palette.accentPrimary,
                palette.panelBackground,
                palette.toolbarBackground,
                palette.menuSelectionAccent,
                palette.clipEmphasisAccent,
                palette.destructiveAccent,
                palette.timingEditAccent,
                palette.playheadRestingAccent,
                palette.playheadMovingAccent,
                palette.waveformAccent,
                palette.inactiveWaveformAccent,
                palette.inactiveClipWaveformSurface
            ]
            .map(String.init(describing:))
            .joined(separator: "|")
        }

        #expect(Set(signatures).count == EditorAccentTheme.allCases.count)
        for palette in palettes.dropFirst() {
            #expect(palette.accentPrimary != palettes[0].accentPrimary)
        }
    }

    @Test func lightPalettesUseReadableInkAndSubduedNonWhiteSurfaces() {
        let lightThemes = EditorAccentTheme.allCases.filter(\.prefersLightAppearance)

        for theme in lightThemes {
            let palette = EditorInterfaceSettings().updatingAccentTheme(theme).palette
            #expect(palette.rowBaseText == palette.primaryText)
            #expect(palette.appBackground != Color.white)
            #expect(palette.panelBackground != Color.white)
            #expect(palette.toolbarBackground != Color.white)
            #expect(palette.badgeBackground != Color.black)
            for surface in [palette.appBackground, palette.panelBackground, palette.popupBackground] {
                #expect(ContrastMath.ratio(of: palette.primaryText, on: surface) >= 4.5)
                #expect(ContrastMath.ratio(of: palette.secondaryText, on: surface) >= 4.5)
                #expect(ContrastMath.ratio(of: palette.mutedText, on: surface) >= 4.5)
            }
        }
    }

    @Test func themeSwatchesPreviewSurfaceHierarchyAndAccent() {
        for theme in EditorAccentTheme.allCases {
            let palette = EditorInterfaceSettings().updatingAccentTheme(theme).palette
            #expect(theme.previewColors.count == 3)
            #expect(theme.previewColors[2] == theme.signatureAccent)
            if theme.appearanceFamily == .split {
                #expect(theme.previewColors[1] == palette.touchWidgetBase)
            }
        }
    }

    @Test func splitThemesRouteEveryDirectControlIslandToTheOppositeLowerSurface() {
        for theme in EditorAccentTheme.splitThemes {
            let palette = EditorInterfaceSettings().updatingAccentTheme(theme).palette
            #expect(palette.hasSplitControlAppearance)
            #expect(palette.usesDarkControlAppearance == theme.usesDarkTouchWidgetAppearance)
            #expect(palette.bottomMenuBackground == palette.touchWidgetBase)
            #expect(palette.controlIslandBackground == palette.touchWidgetBase)
            #expect(palette.controlIslandPrimaryText != palette.primaryText)
        }
        for theme in EditorAccentTheme.darkThemes + EditorAccentTheme.lightThemes {
            let palette = EditorInterfaceSettings().updatingAccentTheme(theme).palette
            #expect(!palette.hasSplitControlAppearance)
            #expect(!palette.usesDarkControlAppearance)
            #expect(palette.bottomMenuBackground == palette.panelBackground)
            #expect(palette.controlIslandBackground == palette.toolbarBackground)
        }
    }

    @Test func fastSearchRulerInkClearsTheControlIslandInEveryTheme() {
        for theme in EditorAccentTheme.allCases {
            let palette = EditorInterfaceSettings().updatingAccentTheme(theme).palette
            let ratio = ContrastMath.ratio(
                of: palette.controlIslandPrimaryText,
                on: palette.controlIslandBackground
            )
            let activeRatio = ContrastMath.ratio(
                of: palette.playbackSearchModeAccent(.fast),
                on: palette.controlIslandBackground
            )
            #expect(
                ratio >= 4.5,
                "\(theme.rawValue) fast-search ruler contrast is \(ratio):1"
            )
            #expect(
                activeRatio >= 3,
                "\(theme.rawValue) active ruler contrast is \(activeRatio):1"
            )
        }
    }

    @Test func softwareKeyboardFollowsTheEditorOrTouchWidgetAppearance() {
        for theme in EditorAccentTheme.allCases {
            let palette = EditorInterfaceSettings().updatingAccentTheme(theme).palette
            if palette.hasSplitControlAppearance {
                #expect(
                    palette.usesDarkSoftwareKeyboardAppearance
                        == palette.usesDarkControlAppearance
                )
            } else {
                #expect(
                    palette.usesDarkSoftwareKeyboardAppearance
                        == !palette.isWhiteModeEnabled
                )
            }
        }
    }

    @Test func splitThemesKeepBothUpperLowerPolarities() {
        let lightUpper = EditorAccentTheme.splitThemes.filter(\.prefersLightAppearance)
        let darkUpper = EditorAccentTheme.splitThemes.filter { !$0.prefersLightAppearance }
        #expect(lightUpper == [
            .auroraContrast, .fluorescentSplit, .neonSplit,
            .moonlitSeaSplit, .pastelSkySplit, .desertSunSplit
        ])
        #expect(darkUpper == [
            .monoContrast, .cobaltSplit, .watercolorSplit,
            .midnightMosaicSplit, .eclipseGardenSplit, .graphiteLagoonSplit
        ])

        for theme in lightUpper {
            let palette = EditorInterfaceSettings().updatingAccentTheme(theme).palette
            #expect(ContrastMath.relativeLuminance(palette.appBackground) > 0.65)
            #expect(
                ContrastMath.relativeLuminance(palette.touchWidgetBase)
                    < ContrastMath.relativeLuminance(palette.appBackground)
            )
        }
        for theme in darkUpper {
            let palette = EditorInterfaceSettings().updatingAccentTheme(theme).palette
            #expect(ContrastMath.relativeLuminance(palette.appBackground) < 0.08)
            #expect(ContrastMath.relativeLuminance(palette.touchWidgetBase) > 0.65)
        }
    }

    @Test func splitThemesUseOneFlatMixedGlobalCanvasColor() {
        for theme in EditorAccentTheme.splitThemes {
            let palette = EditorInterfaceSettings().updatingAccentTheme(theme).palette
            #expect(palette.globalCanvasBackground != palette.surfaceRecessed)
            #expect(palette.globalCanvasBackground != palette.touchWidgetBase)
            let midpointLuminance = ContrastMath.relativeLuminance(palette.globalCanvasBackground)
            let endpoints = [
                ContrastMath.relativeLuminance(palette.surfaceRecessed),
                ContrastMath.relativeLuminance(palette.touchWidgetBase)
            ].sorted()
            #expect(midpointLuminance > endpoints[0])
            #expect(midpointLuminance < endpoints[1])
        }

        for theme in EditorAccentTheme.darkThemes + EditorAccentTheme.lightThemes {
            let palette = EditorInterfaceSettings().updatingAccentTheme(theme).palette
            #expect(palette.globalCanvasBackground == palette.surfaceRecessed)
        }
    }

    @Test func requestedTimelineRolesKeepHandlesThemedAndWaveformsStable() {
        let handleSignatures = EditorAccentTheme.allCases.map { theme in
            let colors = theme.boundaryHandleColors
            return [
                colors.arrowIdle,
                colors.diamondIdle,
                colors.arrowSelected,
                colors.diamondSelected,
                colors.mergePreview,
                colors.moving
            ]
            .map(String.init(describing:))
            .joined(separator: "|")
        }
        let waveformSignatures = EditorAccentTheme.allCases.map { theme in
            let palette = EditorInterfaceSettings().updatingAccentTheme(theme).palette
            #expect(palette.waveformAccent == palette.inactiveWaveformAccent)
            return "\(palette.waveformAccent)|\(palette.inactiveWaveformAccent)"
        }

        #expect(Set(handleSignatures).count == EditorAccentTheme.allCases.count)
        // Every theme owns one stronger waveform value, while active/idle
        // rendering stays identical so Canvas and Metal cannot flash.
        #expect(Set(waveformSignatures).count >= 18)
    }

    @Test func codableRoundTripPreservesAccentTheme() throws {
        for theme in EditorAccentTheme.allCases {
            let original = EditorInterfaceSettings().updatingAccentTheme(theme)
            let data = try JSONEncoder().encode(original)
            let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: data)
            #expect(decoded.accentTheme == theme)
        }
    }

    @Test func legacySettingsWithoutAccentThemeDefaultToBlue() throws {
        // Settings persisted before C1 carry no accentTheme key.
        let json = Data("{\"invertsTrackpadDirection\":true}".utf8)
        let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: json)
        #expect(decoded.accentTheme == .blue)
    }

    @Test func displayPickerShowsTheSelectedThemeNameWithAppearanceGroupLabels() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent(
                    "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+Release.swift"
                ),
            encoding: .utf8
        )

        #expect(source.contains("Text(uiText(accentThemeDisplayName(settings.accentTheme)))"))
        #expect(source.contains("customThemePreviewSwatch"))
        #expect(source.contains("EditorThemeCustomPalette.factorySeed()"))
        #expect(source.contains("settingsAccentThemeCustomTitle"))
        #expect(source.contains("button.settings.accent_theme.custom.edit"))
        #expect(source.contains("button.settings.accent_theme.custom.select"))
        #expect(source.contains("Rectangle()"))
        #expect(source.contains("editorInterfaceSettings.palette.divider"))
        #expect(source.contains("themeGallerySection"))
        #expect(source.contains("settingsAccentThemeMyThemesTitle"))
        #expect(source.contains("themeGalleryColumnCount"))
        #expect(source.contains("LazyVGrid"))
        #expect(source.contains("field.settings.custom_theme.\\(colorID)"))
        #expect(source.contains(".foregroundStyle(customThemeHexFieldForeground)"))
        #expect(source.contains("settingsAccentThemeDarkGroupTitle"))
        #expect(source.contains("settingsAccentThemeLightGroupTitle"))
        #expect(source.contains("settingsAccentThemeSplitGroupTitle"))
        #expect(source.contains("TaptionDesignTokens.semantic.responsive.compact.layoutGap"))
        #expect(source.contains("TaptionDesignTokens.semantic.responsive.regular.cardPadding"))
        #expect(source.contains("TaptionControlMetrics.minimumTouchTargetHeight"))
        #expect(source.contains("replaceAndDeleteUserTheme"))
    }

    @Test func customThemePreviewReusesReadOnlyAppComponents() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent(
                    "Taption/UI/Release/SettingsRelease/EditorThemePreviewScene.swift"
                ),
            encoding: .utf8
        )

        for component in [
            "SubtitleEditorPanelView(",
            "VideoPlayerPanelView(",
            "WaveformPanelView(",
            "SubtitleSegmentsPanelView(",
            "PadBottomMenuBarView(",
            "EditorLayoutTransientPreviewHost(",
            "TimelinePlayheadOverlayView("
        ] {
            #expect(source.contains(component), "missing \\(component)")
        }
        #expect(source.contains(".environment(\\.editorInterfaceSettings, settings)"))
        #expect(source.contains(".allowsHitTesting(false)"))
        #expect(source.contains(".accessibilityHidden(true)"))
        #expect(source.contains(".accessibilityElement(children: .ignore)"))
        #expect(!source.contains("ContentViewModel("))
        #expect(source.contains("inputEnabled: false"))
        #expect(source.contains("allowsEditing: false"))
        #expect(source.contains("player?.isMuted = true"))
        #expect(source.contains("MagnificationGesture()"))
        #expect(source.contains("DragGesture()"))
        #expect(source.contains("EditorWidgetLayoutBuilder.makePadLandscapeLayout("))
        #expect(source.contains("EditorThemePreviewLayout.iPadLandscapeCanvasSize"))
        #expect(source.contains("EditorThemePreviewLayout.aspectFitScale("))
        #expect(source.contains("EditorThemePreviewLayout.boundedOffset("))
        #expect(source.contains(".aspectRatio(EditorThemePreviewLayout.iPadLandscapeAspectRatio"))
        #expect(!source.contains(".frame(width: 264, height: 198)"))
        #expect(!source.contains("viewportWidth: 142"))
        #expect(!source.contains("ForEach(0..<22"))
    }

    @Test func customThemePreviewCapturesLandscapeRendering() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let container = UIViewController()
        let preview = UIHostingController(rootView: EditorThemePreviewScene(
            settings: EditorInterfaceSettings(
                accentTheme: .custom,
                customTheme: try EditorThemeCustomPalette.factorySeed()
            )
        ))
        window.rootViewController = container
        container.addChild(preview)
        container.view.addSubview(preview.view)
        preview.didMove(toParent: container)
        preview.view.frame = CGRect(x: 0, y: 0, width: 496, height: 420)
        window.isHidden = false
        defer { window.isHidden = true }
        try await Task.sleep(for: .seconds(1))
        preview.view.layoutIfNeeded()
        let image = UIGraphicsImageRenderer(bounds: preview.view.bounds).image { _ in
            preview.view.drawHierarchy(in: preview.view.bounds, afterScreenUpdates: true)
        }
        Attachment.record(try #require(image.pngData()), named: "theme-preview-landscape.png")
    }

    @Test func customThemePreviewUsesIPadLandscapeAspectFitGeometry() {
        let canvas = EditorThemePreviewLayout.iPadLandscapeCanvasSize
        #expect(canvas == CGSize(width: 1024, height: 768))
        #expect(abs(EditorThemePreviewLayout.iPadLandscapeAspectRatio - 4.0 / 3.0) < 0.0001)

        let viewport = CGSize(width: 480, height: 360)
        let fittedScale = EditorThemePreviewLayout.aspectFitScale(viewportSize: viewport)
        #expect(abs(fittedScale - 0.46875) < 0.0001)
        #expect(
            EditorThemePreviewLayout.boundedOffset(
                CGSize(width: 100, height: -100),
                viewportSize: viewport,
                fittedScale: fittedScale,
                zoomScale: 1
            ) == .zero
        )
        #expect(
            EditorThemePreviewLayout.boundedOffset(
                CGSize(width: 500, height: -500),
                viewportSize: viewport,
                fittedScale: fittedScale,
                zoomScale: 2
            ) == CGSize(width: 240, height: -180)
        )
    }

    @Test func customHexFieldContrastFollowsTheLiveDraftAppearance() throws {
        let seed = try EditorThemeCustomPalette.factorySeed()
        let light = try EditorThemeCustomPalette(
            baseThemeID: seed.baseThemeID,
            appearanceFamily: "light",
            colors: seed.colors
        )
        let dark = try EditorThemeCustomPalette(
            baseThemeID: seed.baseThemeID,
            appearanceFamily: "dark",
            colors: seed.colors
        )
        let lightUpperSplit = try EditorThemeCustomPalette(
            baseThemeID: seed.baseThemeID,
            appearanceFamily: "split",
            splitArrangement: "lightUpperDarkLower",
            colors: seed.colors
        )

        #expect(CustomThemeHexFieldContrastPolicy.prefersLightAppearance(for: light))
        #expect(!CustomThemeHexFieldContrastPolicy.prefersLightAppearance(for: dark))
        #expect(CustomThemeHexFieldContrastPolicy.prefersLightAppearance(
            for: lightUpperSplit
        ))
    }

    @Test func runtimeSnapshotResolvesCustomAppearanceFromItsOwnPayload() throws {
        let seed = try EditorThemeCustomPalette.factorySeed()
        let light = try EditorThemeCustomPalette(
            baseThemeID: seed.baseThemeID,
            appearanceFamily: EditorAccentTheme.AppearanceFamily.light.rawValue,
            colors: seed.colors
        )
        let split = try EditorThemeCustomPalette(
            baseThemeID: seed.baseThemeID,
            appearanceFamily: EditorAccentTheme.AppearanceFamily.split.rawValue,
            splitArrangement: EditorAccentTheme.SplitArrangement.lightUpperDarkLower.rawValue,
            colors: seed.colors
        )

        #expect(!EditorAccentThemeRuntime.Snapshot(
            theme: .custom,
            customPalette: seed
        ).prefersLightAppearance)
        #expect(EditorAccentThemeRuntime.Snapshot(
            theme: .custom,
            customPalette: light
        ).prefersLightAppearance)
        #expect(EditorAccentThemeRuntime.Snapshot(
            theme: .custom,
            customPalette: split
        ).prefersLightAppearance)
    }

    @Test func customSubtitleMoveChromeFollowsUpperEditorAppearance() throws {
        let seed = try EditorThemeCustomPalette.factorySeed()
        let fixtures: [(EditorThemeCustomPalette, Bool)] = [
            (
                try EditorThemeCustomPalette(
                    baseThemeID: seed.baseThemeID,
                    appearanceFamily: "light",
                    colors: seed.colors
                ),
                true
            ),
            (
                try EditorThemeCustomPalette(
                    baseThemeID: seed.baseThemeID,
                    appearanceFamily: "dark",
                    colors: seed.colors
                ),
                false
            ),
            (
                try EditorThemeCustomPalette(
                    baseThemeID: seed.baseThemeID,
                    appearanceFamily: "split",
                    splitArrangement: "lightUpperDarkLower",
                    colors: seed.colors
                ),
                true
            ),
            (
                try EditorThemeCustomPalette(
                    baseThemeID: seed.baseThemeID,
                    appearanceFamily: "split",
                    splitArrangement: "darkUpperLightLower",
                    colors: seed.colors
                ),
                false
            )
        ]

        for (customTheme, upperIsLight) in fixtures {
            let palette = EditorChromePalette(
                isWhiteModeEnabled: upperIsLight,
                accentTheme: .custom,
                customTheme: customTheme
            )
            #expect(
                palette.subtitleMoveFill
                    == (upperIsLight ? palette.primaryText : palette.surfaceRecessed)
            )
            #expect(
                palette.subtitleMoveText
                    == (upperIsLight ? palette.appBackground : palette.primaryText)
            )
            #expect(
                ContrastMath.ratio(
                    of: palette.subtitleMoveText,
                    on: palette.subtitleMoveFill
                ) >= 4.5
            )
        }
    }
}
