import Foundation
import TaptionThemeKit
import Testing
@testable import Taption

@Suite("Taption Studio Soft visual system")
struct TaptionStudioSoftVisualSystemTests {
    @Test func sharedHierarchyKeepsTheApprovedTypeAndSurfaceScale() {
        #expect(TaptionDesignTokens.catalog.schemaVersion == 1)
        #expect(TaptionTypographyMetrics.screenTitleFontSize == 18)
        #expect(TaptionTypographyMetrics.panelTitleFontSize == 14)
        #expect(TaptionTypographyMetrics.bodyFontSize == 14)
        #expect(TaptionTypographyMetrics.bodyLineSpacing == 4)
        #expect(TaptionTypographyMetrics.sectionTitleFontSize == 16)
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
        #expect(
            TaptionTypographyMetrics.screenTitleFontSize
                == CGFloat(TaptionDesignTokens.semantic.typography.screenTitleFontSize)
        )
        #expect(
            TaptionDesignMetrics.cardCornerRadius
                == CGFloat(TaptionDesignTokens.components.popup.cardCornerRadius)
        )
    }

    @Test func appOwnedPopupMenusUseOneGeometryAndTypeContract() throws {
        #expect(TaptionPopupMetrics.menuWidth == 300)
        #expect(TaptionPopupMetrics.standardCardWidth == 440)
        #expect(TaptionPopupMetrics.compactCardWidth == 360)
        #expect(
            TaptionPopupMetrics.contentPadding
                == TaptionDesignMetrics.standardPadding
        )
        #expect(
            TaptionPopupMetrics.sectionSpacing
                == TaptionDesignMetrics.standardSpacing
        )
        #expect(TaptionPopupMetrics.rowSpacing == TaptionDesignMetrics.compactSpacing)
        #expect(TaptionPopupMetrics.actionSpacing == TaptionPopupMetrics.rowSpacing)
        #expect(
            TaptionPopupMetrics.rowHeight
                == TaptionButtonFamily.listRowAction.metrics.visibleHeight
        )
        #expect(TaptionPopupMetrics.titleFontSize == TaptionTypographyMetrics.screenTitleFontSize)
        #expect(TaptionPopupMetrics.bodyFontSize == TaptionTypographyMetrics.bodyFontSize)
        #expect(TaptionPopupMetrics.actionFontSize == TaptionTypographyMetrics.buttonFontSize)

        let metricsSource = try source("Taption/UI/Common/TaptionControlMetrics.swift")
        #expect(metricsSource.contains("struct TaptionPopupCommandRow: View"))
        #expect(metricsSource.contains("enum TaptionPopupTextRole"))
        #expect(metricsSource.contains("TaptionPopupMetrics.rowHeight"))

        let routedOwners: [(path: String, needles: [String])] = [
            (
                "Taption/UI/Common/SharedEditorBottomMenuViews.swift",
                ["TaptionPopupCommandRow(", "TaptionPopupMetrics.menuWidth"]
            ),
            (
                "Taption/UI/Common/SharedEditorPopupViews.swift",
                ["TaptionPopupMetrics.contentPadding", "TaptionPopupMetrics.actionSpacing"]
            ),
            (
                "Taption/UI/Release/SettingsRelease/EditorSettingsPopupComponents.swift",
                ["TaptionPopupMetrics.actionFontSize", "TaptionPopupMetrics.rowHeight"]
            ),
            (
                "Taption/UI/Release/Features/SubtitleProofreading/SubtitleProofreadingPopupView.swift",
                ["taptionPopupTextStyle(", "TaptionPopupMetrics.rowSpacing"]
            )
        ]

        for owner in routedOwners {
            let ownerSource = try source(owner.path)
            for needle in owner.needles {
                #expect(
                    ownerSource.contains(needle),
                    "Popup owner does not route through the shared contract: (owner.path) / (needle)"
                )
            }
        }
    }

    @Test func everyShippingBooleanControlUsesTheSettingsToggleStandard() throws {
        #expect(TaptionToggleMetrics.trackWidth == 44)
        #expect(TaptionToggleMetrics.trackHeight == 24)
        #expect(TaptionToggleMetrics.thumbDiameter == 18)
        #expect(TaptionToggleMetrics.thumbOffset(isOn: true) == 9)
        #expect(TaptionToggleMetrics.thumbOffset(isOn: false) == -9)
        #expect(TaptionToggleMetrics.disabledOpacity == 0.40)

        let metricsSource = try source("Taption/UI/Common/TaptionControlMetrics.swift")
        #expect(metricsSource.contains("struct TaptionStandardToggleSwitch: View"))
        #expect(metricsSource.contains("struct TaptionStandardToggleStyle: ToggleStyle"))
        #expect(metricsSource.contains("palette.accentPrimaryStrongFill"))
        #expect(metricsSource.contains("palette.subtleControlFill"))
        #expect(metricsSource.contains("TaptionToggleMetrics.selectedThumbOpacity"))
        #expect(metricsSource.contains("palette.primaryText"))

        let contentView = try source("Taption/ContentView.swift")
        #expect(contentView.contains(".toggleStyle(.taptionStandard)"))

        for (path, sharedControl) in [
            (
                "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+Common.swift",
                "SettingsPopupToggleControl("
            ),
            (
                "Taption/UI/Release/WaveformVADRunPopupView.swift",
                "TaptionStandardToggleSwitch(isOn:"
            ),
            (
                "Taption/UI/Common/SharedEditorBottomMenuViews.swift",
                "TaptionStandardToggleSwitch(isOn:"
            )
        ] {
            let ownerSource = try source(path)
            #expect(
                ownerSource.contains(sharedControl),
                "Manual toggle owner does not use the shared switch: \(path)"
            )
        }

        let uiRoot = Self.iosRoot.appendingPathComponent("Taption/UI")
        let enumerator = FileManager.default.enumerator(
            at: uiRoot,
            includingPropertiesForKeys: nil
        )
        while let url = enumerator?.nextObject() as? URL {
            guard url.pathExtension == "swift" else { continue }
            let fileSource = try String(contentsOf: url, encoding: .utf8)
            #expect(
                !fileSource.contains(".toggleStyle(.switch)"),
                "A shipping toggle bypasses the app standard: \(url.lastPathComponent)"
            )
        }
    }

    @Test func appOwnedPopupPanelsShareTheMainScreenCardChrome() throws {
        let metricsSource = try source(
            "Taption/UI/Common/TaptionControlMetrics.swift"
        )
        #expect(metricsSource.contains("func taptionMainScreenPopupChrome"))
        #expect(metricsSource.contains("background(palette.cardBackground)"))
        #expect(metricsSource.contains("TaptionDesignMetrics.cardCornerRadius"))
        #expect(metricsSource.contains(
            "lineWidth: TaptionDesignMetrics.popupBorderWidth"
        ))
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

    /// Owner defect (build 34): "손상된 자막 복구 팝업 스타일이 혼자 다르네.
    /// 통일" — the project-open damage repair OFFER was the last popup drawn by
    /// a system `.alert`, so it was the only one that could not take the shared
    /// card chrome, the shared type scale or the selected theme.
    ///
    /// The alert route is pinned closed and the replacement is pinned to the
    /// palette: a re-introduced `.alert` or any raw color literal inside the
    /// popup fails here, on all 15 themes at once, because nothing in the view
    /// is allowed to name a color the palette does not own.
    @Test func damagedSubtitleRecoveryPopupUsesTheSharedPopupFamily() throws {
        let popupSource = try source("Taption/UI/Common/SharedEditorPopupViews.swift")
        let popup = try #require(
            slice(of: "SubtitleDamageRepairPopupView", in: popupSource),
            "SubtitleDamageRepairPopupView moved — this pin is now blind."
        )

        // One shared container: same card, border, corner and shadow as the
        // Learning popup and the merge/split popups.
        #expect(popup.contains(
            ".taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)"
        ))
        // Every visible role resolves through the palette.
        #expect(popup.contains("editorInterfaceSettings.palette.chromeInk(1)"))
        #expect(popup.contains("editorInterfaceSettings.palette.chromeInk(0.68)"))
        #expect(popup.contains("editorInterfaceSettings.palette.chromeInk(0.88)"))
        #expect(popup.contains("editorInterfaceSettings.palette.chromeOutline(0.22)"))
        #expect(popup.contains("editorInterfaceSettings.palette.accentPrimaryStrongFill"))
        #expect(popup.contains("editorInterfaceSettings.palette.accentOnPrimary"))
        // Shared type scale plus component-token button boxes, no per-view literals.
        #expect(popup.contains("TaptionTypographyMetrics.screenTitleFontSize"))
        #expect(popup.contains("TaptionTypographyMetrics.metadataFontSize"))
        #expect(popup.contains(".taptionButtonFamilyBox(.popupPrimary)"))
        #expect(popup.contains(".taptionButtonFamilyBox(.popupSecondary)"))
        #expect(popup.contains("TaptionDesignMetrics.controlCornerRadius"))
        // No raw color literal may re-enter: that is exactly how the black
        // scrollbar survived six light themes.
        for literal in ["Color.black", "Color.white", "Color.gray", "Color(red:", "UIColor("] {
            #expect(
                !popup.contains(literal),
                "SubtitleDamageRepairPopupView hardcodes \(literal) instead of asking the palette"
            )
        }

        // The presentation side: centered scrim + shared card, and the system
        // alert route stays gone.
        let contentView = try source("Taption/ContentView.swift")
        #expect(contentView.contains("SubtitleDamageRepairPopupView("))
        #expect(contentView.contains("model.editorInterfaceSettings.palette.overlayScrim"))
        #expect(!contentView.contains("isPresented: subtitleDamageRepairPromptBinding"))
        #expect(!contentView.contains("AppUIStrings.subtitleDamageRepairTitle"))
        // Style-only: both decisions still carry the presented prompt value.
        #expect(contentView.contains("model.confirmSubtitleDamageRepair(prompt)"))
        #expect(contentView.contains("model.declineSubtitleDamageRepair(prompt)"))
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

    /// UXD015H B9: a size derived by subtracting from a named size can land
    /// below the 11 pt content floor without any literal the test above sees.
    @Test func chromeDoesNotDeriveFontSizesBelowTheContentFloor() throws {
        let derived = try NSRegularExpression(
            pattern: #"(size|fontSize):\s*[A-Za-z.]*(FontSize|Size)[A-Za-z.]*\s*-\s*[0-9]"#
        )
        for path in Self.typographyPaths {
            let fileSource = try source(path)
            let range = NSRange(fileSource.startIndex..., in: fileSource)
            #expect(
                derived.firstMatch(in: fileSource, range: range) == nil,
                "Derived font size below a named step in \(path)"
            )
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
            "static let markerPopupScrimOpacity = semantic.opacity.markerPopupScrim"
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
        // EditorSettingsPopupView+SpeakerSettings.swift was removed from the
        // target (history: 66b9eec61); a missing path makes this guard throw.
        "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+Release.swift"
    ]

    private static let popupPanelOwnerPaths = [
        "Taption/UI/Common/SharedEditorBottomMenuViews.swift",
        "Taption/UI/Common/SharedEditorHomeViews.swift",
        "Taption/UI/Common/SharedEditorPopupViews.swift",
        "Taption/UI/Common/SubtitleVideoExportProgressPopupView.swift",
        "Taption/UI/Release/ChapterNavigationListPanelView.swift",
        "Taption/UI/Release/EditorCanvasView+Popups.swift",
        "Taption/UI/Release/KeyboardShortcutsHelpView.swift",
        "Taption/UI/Release/PlayheadKnobActionPopupView.swift",
        "Taption/UI/Release/ProjectExportPopupView.swift",
        "Taption/UI/Release/SettingsRelease/EditorSettingsPopupComponents.swift",
        "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift",
        "Taption/UI/Release/SubtitleEditorRowComponents.swift",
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
        "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift",
        // UIS015B F26: owners cleaned of unsupported literal sizes in UI-A.
        "Taption/UI/Release/SpeakerAvatarQuickPickerView.swift",
        "Taption/UI/Release/Features/ClipTransition/ClipTransitionEditor.swift",
        // UIS015B F26 (UI-B): owners cleaned of unsupported literal sizes.
        "Taption/UI/Release/Features/BackgroundBurnedExport/BackgroundBurnedExportStatusView.swift",
        "Taption/UI/Release/Features/BatchCaptionQueue/CollectionQueueOutputStatusView.swift",
        "Taption/UI/Release/Features/SRTDocumentPreview/SRTDocumentPreviewView.swift",
        "Taption/UI/Release/Features/SubtitleTranslation/SubtitleTranslationTabView.swift",
        "Taption/UI/Release/Features/AISettings/AISettingsProviderModelActionsView.swift",
        "Taption/UI/Release/Features/AudioEnhancement/AudioEnhancementView.swift",
        // UXD015H B9: lanes B1-B8 cleaned these owners of unsupported literal sizes.
        "Taption/UI/Release/Components/Help/HelpFeatureAnimationPolicy.swift",
        "Taption/UI/Release/Components/Help/HelpFeatureAnimationView.swift",
        "Taption/UI/Release/Components/Help/HelpFeatureSceneDrawing.swift",
        "Taption/UI/Release/Components/Help/HelpGestureAnimationView.swift",
        "Taption/UI/Release/Components/Help/HelpGestureOverlayView.swift",
        "Taption/UI/Release/Components/Help/HelpGesturePracticePad.swift",
        "Taption/UI/Release/Components/Help/HelpGestureReferenceSection.swift",
        "Taption/UI/Release/Components/Help/HelpGuideActionRowView.swift",
        "Taption/UI/Release/Components/Help/HelpGuideContentsView.swift",
        "Taption/UI/Release/Components/Help/HelpGuideCopy.swift",
        "Taption/UI/Release/Components/Help/HelpGuideImageAreaView.swift",
        "Taption/UI/Release/Components/Help/HelpGuideStepPageView.swift",
        "Taption/UI/Release/Components/Help/HelpGuideSupportViews.swift",
        "Taption/UI/Release/Components/Help/HelpGuideView.swift",
        "Taption/UI/Release/Components/Help/HelpKeyboardVisualView.swift",
        "Taption/UI/Release/Components/Help/HelpLegalDocumentViews.swift",
        "Taption/UI/Release/Components/Help/HelpScreenView.swift",
        "Taption/UI/Release/Components/Help/HelpTouchWidgetGestureIllustration.swift",
        "Taption/UI/Release/Components/Help/HelpTutorialPageView.swift",
        "Taption/UI/Release/Features/BatchCaptionQueue/BatchCaptionQueuePanelView.swift",
        "Taption/UI/Release/VoiceInputPanelComponents.swift",
        "Taption/UI/Release/EditorCanvasView.swift",
        "Taption/UI/Release/Pad/PadBottomMenuBarView.swift",
        "Taption/UI/Release/Phone/PhoneBottomMenuBarView.swift"
    ]

    private static let iosRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    /// The declaration body of one `struct`, so a per-view assertion cannot
    /// false-pass on a neighbour that happens to live in the same file.
    private func slice(of typeName: String, in fileSource: String) -> String? {
        guard let start = fileSource.range(of: "struct \(typeName): View {") else {
            return nil
        }
        let rest = fileSource[start.upperBound...]
        guard let next = rest.range(of: "\nstruct ") else { return String(rest) }
        return String(rest[rest.startIndex..<next.lowerBound])
    }

    private func source(_ path: String) throws -> String {
        try String(
            contentsOf: Self.iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }
}
