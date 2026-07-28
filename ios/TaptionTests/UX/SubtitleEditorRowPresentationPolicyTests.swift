import Testing
import CoreGraphics
@testable import Taption

/// Owner (07-29) 1-A / 1-B / 1-C / 1-E / 1-F contracts.
struct SubtitleEditorRowPresentationPolicyTests {
    private let fps = 30.0

    // MARK: - 1-A: edit mode shows the start time only

    @Test func EditModePinsTheRowToTheStartTimeRegardlessOfSettings() {
        for showsStart in [true, false] {
            for showsEnd in [true, false] {
                let visibility = SubtitleEditorTimeTagVisibilityPolicy.visibility(
                    usesEditModeRowPresentation: true,
                    settingsShowsStart: showsStart,
                    settingsShowsEnd: showsEnd
                )

                #expect(visibility.showsStart)
                #expect(!visibility.showsEnd)
            }
        }
    }

    @Test func NormalModeKeepsTheInterfaceSettingsUnchanged() {
        let bothOn = SubtitleEditorTimeTagVisibilityPolicy.visibility(
            usesEditModeRowPresentation: false,
            settingsShowsStart: true,
            settingsShowsEnd: true
        )
        #expect(bothOn.showsStart)
        #expect(bothOn.showsEnd)

        let startOnly = SubtitleEditorTimeTagVisibilityPolicy.visibility(
            usesEditModeRowPresentation: false,
            settingsShowsStart: true,
            settingsShowsEnd: false
        )
        #expect(startOnly.showsStart)
        #expect(!startOnly.showsEnd)

        let allOff = SubtitleEditorTimeTagVisibilityPolicy.visibility(
            usesEditModeRowPresentation: false,
            settingsShowsStart: false,
            settingsShowsEnd: true
        )
        #expect(!allOff.showsStart)
        #expect(allOff.showsEnd)
    }

    @Test func EditModeDisplayRendersOnlyTheStartCellWhileNormalModeIsUntouched() {
        let editMode = SubtitleRowTimeLabelPolicy.display(
            startSeconds: 1.0,
            endSeconds: 2.0,
            fps: fps,
            rendersTimeTags: true,
            usesEditModeRowPresentation: true,
            settingsShowsStart: true,
            settingsShowsEnd: true,
            format: .clock,
            includesCentiseconds: false
        )
        #expect(editMode.startText == "00:01")
        #expect(editMode.endText == nil)
        #expect(!editMode.showsDivider)

        let normalMode = SubtitleRowTimeLabelPolicy.display(
            startSeconds: 1.0,
            endSeconds: 2.0,
            fps: fps,
            rendersTimeTags: true,
            usesEditModeRowPresentation: false,
            settingsShowsStart: true,
            settingsShowsEnd: true,
            format: .clock,
            includesCentiseconds: false
        )
        #expect(normalMode.startText == "00:01")
        #expect(normalMode.endText == "00:02")
        #expect(normalMode.showsDivider)
    }

    @Test func HiddenTimeTagColumnStillWinsOverTheEditModeOverride() {
        let display = SubtitleRowTimeLabelPolicy.display(
            startSeconds: 1.0,
            endSeconds: 2.0,
            fps: fps,
            rendersTimeTags: false,
            usesEditModeRowPresentation: true,
            settingsShowsStart: true,
            settingsShowsEnd: true,
            format: .clock,
            includesCentiseconds: false
        )
        #expect(!display.showsAnyLabel)
    }

    @Test func EditModeIsResolvedFromTheUIModeWithoutTheKeyboardGate() {
        #expect(
            SubtitleEditorEditingChromePolicy.usesEditModeRowPresentation(
                editorUIMode: .landscapeEditing
            )
        )
        #expect(
            SubtitleEditorEditingChromePolicy.usesEditModeRowPresentation(
                editorUIMode: .portraitEditing
            )
        )
        #expect(
            !SubtitleEditorEditingChromePolicy.usesEditModeRowPresentation(
                editorUIMode: .landscapeNormal
            )
        )
        #expect(
            !SubtitleEditorEditingChromePolicy.usesEditModeRowPresentation(
                editorUIMode: nil
            )
        )
        // Unlike the auxiliary-chrome hide, this does not need the keyboard.
        #expect(
            !SubtitleEditorEditingChromePolicy.hidesAuxiliaryChrome(
                editorUIMode: .landscapeEditing,
                keyboardHeight: 0
            )
        )
    }

    // MARK: - 1-B: in-place full-text overlay

    @Test func HighlightOverlayShowsOnlyForTheEditModePlayheadRow() {
        #expect(
            SubtitleEditorHighlightFullTextOverlayPolicy.showsOverlay(
                usesEditModeRowPresentation: true,
                isHighlightedSubtitle: true,
                isEditingThisRowText: false,
                isGap: false,
                hasText: true
            )
        )
        #expect(
            !SubtitleEditorHighlightFullTextOverlayPolicy.showsOverlay(
                usesEditModeRowPresentation: false,
                isHighlightedSubtitle: true,
                isEditingThisRowText: false,
                isGap: false,
                hasText: true
            )
        )
        #expect(
            !SubtitleEditorHighlightFullTextOverlayPolicy.showsOverlay(
                usesEditModeRowPresentation: true,
                isHighlightedSubtitle: false,
                isEditingThisRowText: false,
                isGap: false,
                hasText: true
            )
        )
    }

    @Test func HighlightOverlayNeverCoversTheRowThatOwnsTheCaret() {
        #expect(
            !SubtitleEditorHighlightFullTextOverlayPolicy.showsOverlay(
                usesEditModeRowPresentation: true,
                isHighlightedSubtitle: true,
                isEditingThisRowText: true,
                isGap: false,
                hasText: true
            )
        )
    }

    @Test func HighlightOverlaySkipsGapsAndEmptyText() {
        #expect(
            !SubtitleEditorHighlightFullTextOverlayPolicy.showsOverlay(
                usesEditModeRowPresentation: true,
                isHighlightedSubtitle: true,
                isEditingThisRowText: false,
                isGap: true,
                hasText: true
            )
        )
        #expect(
            !SubtitleEditorHighlightFullTextOverlayPolicy.showsOverlay(
                usesEditModeRowPresentation: true,
                isHighlightedSubtitle: true,
                isEditingThisRowText: false,
                isGap: false,
                hasText: false
            )
        )
    }

    // MARK: - 1-C: unified trailing lane (B-3 mismatch #9b)

    @Test func TrailingLaneOrdersWarningDirectlyAheadOfTheSourceLabel() {
        #expect(
            SubtitleEditorRowTrailingLanePolicy.order == [
                .markerFlag,
                .warningIcon,
                .sourceLabel,
                .deleteControl
            ]
        )
        let warningIndex = SubtitleEditorRowTrailingLanePolicy.order
            .firstIndex(of: .warningIcon)
        let labelIndex = SubtitleEditorRowTrailingLanePolicy.order
            .firstIndex(of: .sourceLabel)
        #expect(warningIndex != nil)
        #expect(labelIndex != nil)
        #expect((labelIndex ?? 0) == (warningIndex ?? 0) + 1)
    }

    @Test func TrailingLaneKeepsTheSameRelativeOrderWhenElementsAreMissing() {
        #expect(
            SubtitleEditorRowTrailingLanePolicy.elements(
                hasMarker: false,
                hasWarning: true,
                hasSourceLabel: true
            ) == [.warningIcon, .sourceLabel, .deleteControl]
        )
        // Assumption recorded for the owner: a row with no source label keeps
        // the warning triangle in the same trailing anchor.
        #expect(
            SubtitleEditorRowTrailingLanePolicy.elements(
                hasMarker: false,
                hasWarning: true,
                hasSourceLabel: false
            ) == [.warningIcon, .deleteControl]
        )
        #expect(
            SubtitleEditorRowTrailingLanePolicy.elements(
                hasMarker: true,
                hasWarning: false,
                hasSourceLabel: false
            ) == [.markerFlag, .deleteControl]
        )
    }

    @Test func SourceLabelOwnsAFixedColumnCountedByTheTextWrapBudget() {
        #expect(SubtitleEditorPanelLayoutMetrics.subtitleSourceLabelColumnWidth == 68)
        // The wrap budget must actually contain the label column; before this
        // change it was a flat 104 that ignored the label entirely, so every
        // display line tail-truncated.
        #expect(
            SubtitleEditorPanelLayoutMetrics.subtitleTextFixedLaneBudget
                > SubtitleEditorPanelLayoutMetrics.subtitleSourceLabelColumnWidth
        )
        #expect(SubtitleEditorPanelLayoutMetrics.subtitleTextFixedLaneBudget > 104)
        let wide = SubtitleEditorPanelLayoutMetrics.subtitleTextWrappingWidth(
            forPanelWidth: 900
        )
        let narrow = SubtitleEditorPanelLayoutMetrics.subtitleTextWrappingWidth(
            forPanelWidth: 600
        )
        #expect(wide > narrow)
    }

    // MARK: - 1-E: normal-mode marker preview popup

    @Test func MarkerPreviewPopupIsNormalModeOnly() {
        #expect(
            SubtitleEditorMarkerPreviewPopupPolicy.showsPopup(
                usesEditModeRowPresentation: false,
                hasHighlightedSubtitle: true,
                markerCount: 1
            )
        )
        #expect(
            !SubtitleEditorMarkerPreviewPopupPolicy.showsPopup(
                usesEditModeRowPresentation: true,
                hasHighlightedSubtitle: true,
                markerCount: 1
            )
        )
        #expect(
            !SubtitleEditorMarkerPreviewPopupPolicy.showsPopup(
                usesEditModeRowPresentation: false,
                hasHighlightedSubtitle: false,
                markerCount: 1
            )
        )
        #expect(
            !SubtitleEditorMarkerPreviewPopupPolicy.showsPopup(
                usesEditModeRowPresentation: false,
                hasHighlightedSubtitle: true,
                markerCount: 0
            )
        )
    }

    @Test func MarkerPreviewPopupStacksUpToFourCards() {
        #expect(SubtitleEditorMarkerPreviewPopupPolicy.maximumStackedPopupCount == 4)
        #expect(SubtitleEditorMarkerPreviewPopupPolicy.stackedMarkerCount(0) == 0)
        #expect(SubtitleEditorMarkerPreviewPopupPolicy.stackedMarkerCount(3) == 3)
        #expect(SubtitleEditorMarkerPreviewPopupPolicy.stackedMarkerCount(9) == 4)
    }

    @Test func MarkerPreviewPopupHugsTheEditorFrameByOnePoint() {
        #expect(SubtitleEditorMarkerPreviewPopupPolicy.outerMargin == 1)
    }

    // MARK: - 1-F: editor top typography

    @Test func SubtitleCountReadoutGrewByTwoPoints() {
        #expect(EditorSourceTitleTypography.subtitleCountFontSize == 11)
    }

    @Test func SubtitleFilenameBottomAttachesToTheTopRailWithoutChangingItsHeight() {
        let lift: CGFloat = 0
        let reservation = SubtitleEditorPanelLayoutMetrics.topActionRailReservation(
            topMenuRailLift: lift
        )
        let topPadding = SubtitleEditorPanelLayoutMetrics.subtitleFilenameTopPadding(
            topMenuRailLift: lift
        )

        // The label sits at the BOTTOM of the reserved rail (directly above
        // row one), and the reservation itself — the value the editor viewport
        // height and its fixed-center clamp are derived from — is untouched.
        #expect(topPadding > SubtitleEditorPanelLayoutMetrics.topActionRailTopPadding)
        #expect(
            topPadding + EditorSourceTitleTypography.filenameLineHeight
                <= reservation + 0.001
        )
        #expect(
            reservation == SubtitleEditorPanelLayoutMetrics.topActionRailReservation(
                topMenuRailLift: lift
            )
        )
    }

    @Test func SubtitleFilenameTopPaddingNeverGoesNegativeOnALiftedRail() {
        let padding = SubtitleEditorPanelLayoutMetrics.subtitleFilenameTopPadding(
            topMenuRailLift: 999
        )
        #expect(padding == SubtitleEditorPanelLayoutMetrics.topActionRailTopPadding)
    }
}
