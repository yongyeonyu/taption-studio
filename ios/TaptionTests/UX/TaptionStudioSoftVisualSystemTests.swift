import Foundation
import Testing
@testable import Taption

@Suite("Taption Studio Soft visual system")
struct TaptionStudioSoftVisualSystemTests {
    @Test func sharedHierarchyKeepsTheApprovedTypeAndSurfaceScale() {
        #expect(TaptionTypographyMetrics.screenTitleFontSize == 18)
        #expect(TaptionTypographyMetrics.panelTitleFontSize == 14)
        #expect(TaptionTypographyMetrics.bodyFontSize == 14)
        #expect(TaptionTypographyMetrics.buttonFontSize == 14)
        #expect(TaptionTypographyMetrics.metadataFontSize == 11)
        #expect(TaptionTypographyMetrics.timecodeFontSize == 12)

        #expect(TaptionDesignMetrics.microCornerRadius == 6)
        #expect(TaptionDesignMetrics.controlCornerRadius == 10)
        #expect(TaptionDesignMetrics.cardCornerRadius == 14)
        #expect(TaptionDesignMetrics.modalScrimOpacity == 0.26)
        #expect(TaptionControlMetrics.minimumTouchTargetHeight == 44)
        #expect(
            TaptionControlMetrics.popupTitleFontSize
                == TaptionTypographyMetrics.screenTitleFontSize
        )
    }

    @Test func appOwnedPopupPanelsShareTheMainScreenCardChrome() throws {
        let metricsSource = try source(
            "Taption/UI/Common/TaptionControlMetrics.swift"
        )
        #expect(metricsSource.contains("func taptionMainScreenPopupChrome"))
        #expect(metricsSource.contains("background(palette.cardBackground)"))
        #expect(metricsSource.contains("TaptionDesignMetrics.cardCornerRadius"))
        #expect(metricsSource.contains(".stroke(palette.cardBorder, lineWidth: 1)"))
        #expect(metricsSource.contains("TaptionDesignMetrics.cardShadowRadius"))
        #expect(!metricsSource.contains("static let popupShadowRadius"))

        for path in Self.popupPanelOwnerPaths {
            let fileSource = try source(path)
            #expect(
                fileSource.contains(".taptionMainScreenPopupChrome("),
                "Popup owner does not use the main-screen card chrome: \(path)"
            )
        }

        // Owner (07-29) 1-E: the subtitle editor marker preview deliberately
        // left the main-screen card family and adopted the playhead
        // subtitle-preview widget language instead (compact radius,
        // low-emphasis hairline, same drop shadow). Pin that route with the
        // same strictness so it can neither drift back to ad-hoc chrome nor
        // silently rejoin the card family without an owner decision.
        let markerPreviewSource = try source(
            "Taption/UI/Release/SubtitleEditorMarkerPreviewPopupView.swift"
        )
        #expect(!markerPreviewSource.contains(".taptionMainScreenPopupChrome("))
        #expect(markerPreviewSource.contains(
            ".background(settings.palette.warningPreviewDimmedBackground)"
        ))
        #expect(markerPreviewSource.contains(
            "cornerRadius: SubtitleEditorMarkerPreviewPopupPolicy.popupCornerRadius"
        ))
        #expect(markerPreviewSource.contains(
            ".stroke(settings.palette.cardBorder, lineWidth: 1)"
        ))
        #expect(markerPreviewSource.contains(
            ".shadow(color: settings.palette.floatingCardShadow, radius: 3, y: 1)"
        ))
    }

    @Test func normalSubtitleSelectionUsesTheThreePointLeadingAccent() throws {
        #expect(
            SubtitleEditorPanelLayoutMetrics.selectionLeadingAccentWidth == 3
        )

        let panelSource = try source(
            "Taption/UI/Release/SubtitleEditorPanelView.swift"
        )
        let rowSource = try source(
            "Taption/UI/Release/SubtitleEditorRowView.swift"
        )
        let retainedSurfaceSource = try source(
            "Taption/UI/Release/SubtitleEditorScrubTranscriptSurface.swift"
        )

        #expect(panelSource.contains("usesLeadingAccent: true"))
        #expect(rowSource.contains(".selectionLeadingAccentWidth"))
        #expect(
            retainedSurfaceSource.contains(
                "presentation.selectionAppearance.usesLeadingAccent"
            )
        )
    }

    @Test func nonTimelinePopupsDoNotReintroduceSquareCardChrome() throws {
        for path in Self.softSurfacePaths {
            let fileSource = try source(path)
            #expect(
                !fileSource.contains("RoundedRectangle(cornerRadius: 0"),
                "Legacy square card chrome returned in \(path)"
            )
            #expect(
                !fileSource.contains(".overlay(Rectangle().stroke"),
                "Legacy full-strength square outline returned in \(path)"
            )
        }
    }

    @Test func nonTimelineChromeKeepsTheSharedTypographyHierarchy() throws {
        let unsupportedLiteralSizes = [
            "size: 8,",
            "size: 9,",
            "size: 10,",
            "size: 13,",
            "size: 15,",
            "size: 16,",
            "size: 17,",
            "size: 20,",
            "size: 22,",
            "size: 24,"
        ]
        for path in Self.typographyPaths {
            let fileSource = try source(path)
            for literal in unsupportedLiteralSizes {
                #expect(
                    !fileSource.contains(literal),
                    "Unsupported font size \(literal) returned in \(path)"
                )
            }
        }
    }

    @Test func modalScrimsUseTheSemanticTwentySixPercentToken() throws {
        let paletteSource = try source(
            "Taption/UX/Common/EditorChromePalette.swift"
        )
        #expect(
            paletteSource.contains(
                "Color.black.opacity(TaptionDesignMetrics.modalScrimOpacity)"
            )
        )

        let uiRoot = Self.iosRoot.appendingPathComponent("Taption/UI")
        let enumerator = FileManager.default.enumerator(
            at: uiRoot,
            includingPropertiesForKeys: nil
        )
        while let url = enumerator?.nextObject() as? URL {
            guard url.pathExtension == "swift" else { continue }
            let fileSource = try String(contentsOf: url, encoding: .utf8)
            #expect(!fileSource.contains("Color.black.opacity(0.58)"))
            #expect(!fileSource.contains("Color.black.opacity(0.65)"))
            #expect(!fileSource.contains("Color.black.opacity(0.75)"))
        }
    }

    @Test func splitPopupRemainsUndimmedWhileOtherTouchPopupsUseTheToken() throws {
        let popupSource = try source(
            "Taption/UI/Release/TouchWidgetPopupViews.swift"
        )
        #expect(popupSource.contains("if kind != \"split\""))
        #expect(
            popupSource.contains(
                "editorInterfaceSettings.palette.overlayScrim"
            )
        )
    }

    @Test func markerModalPopupsUseFiftyPercentScrim() throws {
        let metricsSource = try source(
            "Taption/UI/Common/TaptionControlMetrics.swift"
        )
        let memoSource = try source(
            "Taption/UI/Release/TimelineMarkerMemoPopupView.swift"
        )
        let actionSource = try source(
            "Taption/UI/Release/PlayheadKnobActionPopupView.swift"
        )

        #expect(metricsSource.contains(
            "static let markerPopupScrimOpacity: Double = 0.50"
        ))
        for popupSource in [memoSource, actionSource] {
            #expect(popupSource.contains(
                "Color.black.opacity(TaptionDesignMetrics.markerPopupScrimOpacity)"
            ))
        }
    }

    @Test func homeEmptyStateHasIconGuidanceAndNoPerimeterCard() throws {
        let homeSource = try source(
            "Taption/UI/Common/SharedEditorHomeViews.swift"
        )
        let emptyStateStart = try #require(
            homeSource.range(of: "private var emptyState: some View")
        )
        let entryListStart = try #require(
            homeSource.range(
                of: "private var entryList: some View",
                range: emptyStateStart.upperBound..<homeSource.endIndex
            )
        )
        let emptyStateSource = String(
            homeSource[
                emptyStateStart.lowerBound..<entryListStart.lowerBound
            ]
        )

        #expect(emptyStateSource.contains("Image(systemName: \"tray\")"))
        #expect(emptyStateSource.contains("projectBrowserEmptyTitle"))
        #expect(emptyStateSource.contains("projectBrowserEmptyDetail"))
        #expect(
            emptyStateSource.contains(
                "panel.project_browser.empty_state"
            )
        )
        #expect(!emptyStateSource.contains(".stroke("))
    }

    private static let softSurfacePaths = [
        "Taption/UI/Common/SharedEditorPopupViews.swift",
        "Taption/UI/Common/SharedEditorHomeViews.swift",
        "Taption/UI/Common/SubtitleVideoExportProgressPopupView.swift",
        "Taption/UI/Release/ChapterNavigationListPanelView.swift",
        "Taption/UI/Release/KeyboardShortcutsHelpView.swift",
        "Taption/UI/Release/PlayheadKnobActionPopupView.swift",
        "Taption/UI/Release/ProjectExportPopupView.swift",
        "Taption/UI/Release/SubtitleStylePanelView.swift",
        "Taption/UI/Release/SubtitleStylePanelView+Background.swift",
        "Taption/UI/Release/SubtitleStylePanelView+Export.swift",
        "Taption/UI/Release/SubtitleStylePanelView+Presets.swift",
        "Taption/UI/Release/SubtitleStylePanelView+Speaker.swift",
        "Taption/UI/Release/SubtitleStylePanelView+Text.swift",
        "Taption/UI/Release/TouchWidgetPopupViews.swift",
        "Taption/UI/Release/VideoPlayerPanelOverlays.swift",
        "Taption/UI/Release/VideoTimelinePopupViews.swift",
        "Taption/UI/Release/WaveformVADRunPopupView.swift",
        "Taption/UI/Release/Components/Help/ContextHelpPopupView.swift",
        "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+Release.swift",
        "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+SpeakerSettings.swift",
        "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+VADSettings.swift"
    ]

    private static let popupPanelOwnerPaths = [
        "Taption/UI/Common/SharedEditorBottomMenuViews.swift",
        "Taption/UI/Common/SharedEditorHomeViews.swift",
        "Taption/UI/Common/SharedEditorPopupViews.swift",
        "Taption/UI/Common/SubtitleVideoExportProgressPopupView.swift",
        "Taption/UI/Release/ChapterNavigationListPanelView.swift",
        "Taption/UI/Release/Components/Help/ContextHelpPopupView.swift",
        "Taption/UI/Release/EditorCanvasView+Popups.swift",
        "Taption/UI/Release/KeyboardShortcutsHelpView.swift",
        "Taption/UI/Release/PlayheadKnobActionPopupView.swift",
        "Taption/UI/Release/ProjectExportPopupView.swift",
        "Taption/UI/Release/SettingsRelease/EditorSettingsPopupComponents.swift",
        "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift",
        "Taption/UI/Release/SubtitleEditorRowComponents.swift",
        "Taption/UI/Release/SubtitleLearning/SubtitleLearningHostView.swift",
        "Taption/UI/Release/SubtitleStylePanelView.swift",
        "Taption/UI/Release/SubtitleStylePanelView+Presets.swift",
        "Taption/UI/Release/SubtitleStylePanelView+Speaker.swift",
        "Taption/UI/Release/TimelineMarkerMemoPopupView.swift",
        "Taption/UI/Release/TouchWidgetPopupViews.swift",
        "Taption/UI/Release/VideoPlayerPanelOverlays.swift",
        "Taption/UI/Release/VideoTimelinePopupViews.swift",
        "Taption/UI/Release/WaveformVADRunPopupView.swift"
    ]

    private static let typographyPaths = [
        "Taption/UI/Common/SharedEditorHomeViews.swift",
        "Taption/UI/Common/SharedEditorPopupViews.swift",
        "Taption/UI/Common/SubtitleVideoExportProgressPopupView.swift",
        "Taption/UI/Release/ChapterNavigationListPanelView.swift",
        "Taption/UI/Release/KeyboardShortcutsHelpView.swift",
        "Taption/UI/Release/PlayheadKnobActionPopupView.swift",
        "Taption/UI/Release/ProjectExportPopupView.swift",
        "Taption/UI/Release/SubtitleStylePanelView.swift",
        "Taption/UI/Release/SubtitleStylePanelView+Background.swift",
        "Taption/UI/Release/SubtitleStylePanelView+Export.swift",
        "Taption/UI/Release/SubtitleStylePanelView+Presets.swift",
        "Taption/UI/Release/SubtitleStylePanelView+Speaker.swift",
        "Taption/UI/Release/SubtitleStylePanelView+Text.swift",
        "Taption/UI/Release/TouchWidgetPopupViews.swift",
        "Taption/UI/Release/VideoTimelinePopupViews.swift",
        "Taption/UI/Release/WaveformVADRunPopupView.swift",
        "Taption/UI/Release/SettingsRelease/EditorSettingsPopupComponents.swift",
        "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+Common.swift",
        "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+Release.swift",
        "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift"
    ]

    private static let iosRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    private func source(_ path: String) throws -> String {
        try String(
            contentsOf: Self.iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }
}
