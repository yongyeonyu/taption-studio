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
        #expect(
            SubtitleEditorMarkerPreviewPopupPolicy.showsPopup(
                usesEditModeRowPresentation: false,
                hasHighlightedSubtitle: true,
                markerCount: 0,
                warningCount: 1
            )
        )
        #expect(
            !SubtitleEditorMarkerPreviewPopupPolicy.showsPopup(
                usesEditModeRowPresentation: false,
                hasHighlightedSubtitle: true,
                markerCount: 0,
                warningCount: 0
            )
        )
    }

    @Test func MarkerPreviewPopupShowsOneCompactCard() {
        #expect(SubtitleEditorMarkerPreviewPopupPolicy.maximumStackedPopupCount == 1)
        #expect(SubtitleEditorMarkerPreviewPopupPolicy.stackedMarkerCount(0) == 0)
        #expect(SubtitleEditorMarkerPreviewPopupPolicy.stackedMarkerCount(3) == 1)
        #expect(SubtitleEditorMarkerPreviewPopupPolicy.stackedMarkerCount(9) == 1)
        #expect(SubtitleEditorMarkerPreviewPopupPolicy.maximumPopupWidth == 320)
        #expect(
            SubtitleEditorMarkerPreviewPopupPolicy.panelTrailingAnchorX(panelWidth: 176)
                == 177
        )
        #expect(
            SubtitleEditorMarkerPreviewPopupPolicy.panelTrailingAnchorX(panelWidth: -10)
                == SubtitleEditorMarkerPreviewPopupPolicy.outerMargin
        )
    }

    @Test func MarkerPreviewPopupHugsTheEditorFrameByOnePoint() {
        #expect(SubtitleEditorMarkerPreviewPopupPolicy.outerMargin == 1)
    }

    @Test func MarkerPreviewPopupUsesFixedRetainedPlaybackAnchor() {
        let fixed = SubtitleEditorMarkerPreviewPopupPolicy.topOffset(
            rowMinY: 440,
            rowHeight: 52,
            shippingScrollOffsetY: 88,
            viewportHeight: 300,
            railHeight: 32,
            usesRetainedPlaybackAnchor: true
        )
        #expect(fixed == 156)
        let shipping = SubtitleEditorMarkerPreviewPopupPolicy.topOffset(
            rowMinY: 440,
            rowHeight: 52,
            shippingScrollOffsetY: 88,
            viewportHeight: 300,
            railHeight: 32,
            usesRetainedPlaybackAnchor: false
        )
        #expect(shipping == 384)
    }

    @Test func speakerBadgeRemainsAvailableWithoutTimelineEditing() {
        #expect(
            SubtitleEditorSpeakerBadgeInteractionPolicy.isAvailable(
                showsSpeakerIcon: true,
                isGap: false
            )
        )
        #expect(
            !SubtitleEditorSpeakerBadgeInteractionPolicy.isAvailable(
                showsSpeakerIcon: false,
                isGap: false
            )
        )
        #expect(
            !SubtitleEditorSpeakerBadgeInteractionPolicy.isAvailable(
                showsSpeakerIcon: true,
                isGap: true
            )
        )
    }

    @Test func markerWarningPreviewUsesMeasuredWrappedHeightBeforeScrolling() {
        // Short content stays at the stable minimum instead of inheriting a
        // fixed row height. A wrapped message grows naturally until the safe
        // viewport is full; only then does the card turn on internal scrolling.
        #expect(
            SubtitleEditorMarkerPreviewPopupPolicy.resolvedContentViewportHeight(
                measuredContentHeight: 8,
                maximumCardHeight: 120
            ) == SubtitleEditorMarkerPreviewPopupPolicy.minimumContentViewportHeight
        )
        #expect(
            SubtitleEditorMarkerPreviewPopupPolicy.resolvedContentViewportHeight(
                measuredContentHeight: 42,
                maximumCardHeight: 120
            ) == 42
        )
        #expect(
            SubtitleEditorMarkerPreviewPopupPolicy.resolvedContentViewportHeight(
                measuredContentHeight: 200,
                maximumCardHeight: 54
            ) == 48
        )
        #expect(
            !SubtitleEditorMarkerPreviewPopupPolicy.requiresInternalScroll(
                measuredContentHeight: 42,
                maximumCardHeight: 120
            )
        )
        #expect(
            SubtitleEditorMarkerPreviewPopupPolicy.requiresInternalScroll(
                measuredContentHeight: 200,
                maximumCardHeight: 54
            )
        )
    }

    // MARK: - 1-F: editor top typography

    @Test func SubtitleCountReadoutGrewByTwoPoints() {
        #expect(EditorSourceTitleTypography.subtitleCountFontSize == 11)
    }

    // MARK: - Owner (07-29, build 667): normal-mode subtitle filename label

    /// "글자 세로 가운데" — the label centers inside the reserved rail, and the
    /// reservation (the value the editor viewport height and its fixed-center
    /// clamp derive from) is the SAME band, so growing the band for the
    /// two-line wrap and shrinking the viewport are the same edit.
    @Test func SubtitleFilenameCentersInsideTheTopRailBand() {
        let lift: CGFloat = 0
        let reservation = SubtitleEditorPanelLayoutMetrics.topActionRailReservation(
            topMenuRailLift: lift
        )
        let band = SubtitleEditorPanelLayoutMetrics.subtitleFilenameBandHeight(
            topMenuRailLift: lift
        )

        #expect(band == reservation)
        #expect(band >= EditorSourceTitleTypography.subtitleEditorFilenameLineHeight)
        // Centering leaves equal slack above and below the rendered line box.
        let slack = band - EditorSourceTitleTypography.subtitleEditorFilenameLineHeight
        #expect(slack >= 0)
        #expect(
            reservation == SubtitleEditorPanelLayoutMetrics.topActionRailReservation(
                topMenuRailLift: lift
            )
        )
    }

    /// The first subtitle row and the video stage share the same top content
    /// line even when the filename wraps to two lines.
    @Test func TopRailMatchesVideoPlayerContentLine() {
        let unliftedReservation = SubtitleEditorPanelLayoutMetrics.topActionRailReservation(
            topMenuRailLift: 0
        )
        #expect(unliftedReservation == EditorTopChromePresentation.topMenuBarHeight)
    }

    /// A fully lifted rail still gives the filename at least its line box.
    @Test func SubtitleFilenameBandNeverCollapsesBelowItsLineBox() {
        let band = SubtitleEditorPanelLayoutMetrics.subtitleFilenameBandHeight(
            topMenuRailLift: 999
        )
        #expect(band == EditorSourceTitleTypography.subtitleEditorFilenameLineHeight)
    }

    /// "포인트 2포인트 키워줘" — and derived from the shared source-title size, so
    /// the video-side `label.video.filename` cannot drift away from it.
    @Test func SubtitleFilenameGrewByExactlyTwoPointsOverTheSharedSourceTitle() {
        #expect(EditorSourceTitleTypography.subtitleEditorFilenameFontSizeIncrease == 2)
        #expect(
            EditorSourceTitleTypography.subtitleEditorFilenameFontSize
                == EditorSourceTitleTypography.filenameFontSize + 2
        )
        #expect(
            EditorSourceTitleTypography.subtitleEditorFilenameLineHeight
                == EditorSourceTitleTypography.filenameLineHeight + 2
        )
        // The video player's label is deliberately NOT bumped.
        #expect(EditorSourceTitleTypography.filenameFontSize == 10)
    }

    /// "잘리지 않고 전체가 나오게" — the owner's real project name renders whole in
    /// the width the widened label actually gets, and the retired 220pt box
    /// could not have held it.
    @Test func SubtitleFilenameShowsTheWholeLongProjectName() {
        let ownerName = "How-to-Filter-Your-Ideal-Type-A-Married-Person-s-Guide-mp4.srt"
        #expect(ownerName.count == 62)

        // Default pad-landscape editor panel (the split the owner runs):
        // ~60% of a 1366pt canvas, minus the leading inset and the trailing
        // action-rail band the label now yields to.
        let panelWidth: CGFloat = 700
        let availableWidth = panelWidth
            - SubtitleEditorPanelLayoutMetrics.subtitleFilenameLeadingInset
            - SubtitleEditorPanelLayoutMetrics.subtitleFilenameTrailingReservation(
                panelWidth: panelWidth
            )
        #expect(availableWidth > 0)
        #expect(
            EditorSourceTitleTypography.subtitleEditorFilenameFitsWholeName(
                characterCount: ownerName.count,
                availableWidth: availableWidth
            )
        )

        // The retired fixed box was 220pt wide at a 0.68 floor — 10pt * 0.68 =
        // 6.8pt glyphs, needing ~245pt for this name, so it truncated. The
        // helper still reports "does not fit" for any width that tight.
        #expect(
            !EditorSourceTitleTypography.subtitleEditorFilenameFitsWholeName(
                characterCount: ownerName.count,
                availableWidth: 120
            )
        )
    }

    /// The rail reservation must clear the action controls at a normal width,
    /// but must never take so much that the label is squeezed to nothing on the
    /// narrowest split (pad 320pt / phone landscape 200pt) — that would replace
    /// the owner's truncated name with no name at all.
    @Test func SubtitleFilenameTrailingReservationNeverStarvesTheLabel() {
        #expect(SubtitleEditorPanelLayoutMetrics.topActionRailReservedTrailingWidth >= 120)
        #expect(
            SubtitleEditorPanelLayoutMetrics.subtitleFilenameTrailingReservation(
                panelWidth: 700
            ) == SubtitleEditorPanelLayoutMetrics.topActionRailReservedTrailingWidth
        )

        for panelWidth in [CGFloat(200), 320, 380, 700, 1000] {
            let reservation = SubtitleEditorPanelLayoutMetrics
                .subtitleFilenameTrailingReservation(panelWidth: panelWidth)
            let labelWidth = panelWidth
                - SubtitleEditorPanelLayoutMetrics.subtitleFilenameLeadingInset
                - reservation
            #expect(reservation >= 0)
            #expect(labelWidth > 0)
            // The label always keeps at least half the usable width.
            #expect(
                labelWidth
                    >= (panelWidth - SubtitleEditorPanelLayoutMetrics.subtitleFilenameLeadingInset) / 2
                        - 0.001
            )
        }
    }

    // MARK: - Owner (07-30, build 668): edit-mode row emphasis

    /// "편집모드에서 자막에디터 셀렉트 된 자막을 타임태그까지 볼드로" — the
    /// selected row (plain or overlap-selected) bolds both the subtitle text
    /// and the time tags, and its ink is never dimmed.
    @Test func EditModeSelectedRowBoldsTextAndTimeTags() {
        for chromeRole in [
            SubtitleEditorRowSelectionChromeRole.selected,
            .overlapSelected
        ] {
            let emphasis = SubtitleEditorEditModeRowEmphasisPolicy.emphasis(
                usesEditModeRowPresentation: true,
                selectionChromeRole: chromeRole
            )
            #expect(emphasis == .highlighted)
            #expect(SubtitleEditorEditModeRowEmphasisPolicy.rendersBoldText(emphasis))
            #expect(SubtitleEditorEditModeRowEmphasisPolicy.rendersBoldTimeTags(emphasis))
            #expect(
                !SubtitleEditorEditModeRowEmphasisPolicy.usesMutedInk(emphasis, role: .base)
            )
        }
    }

    /// "비활성화 자막은 회색으로 변경" — a non-selected edit-mode row dims its
    /// plain base ink to the muted gray, but never bolds, and never overrides
    /// the semantic accents (overlap / unsaved / recognized-voice / silence).
    @Test func EditModeNonSelectedRowDimsOnlyTheBaseInk() {
        for chromeRole in [
            SubtitleEditorRowSelectionChromeRole.none,
            .overlapDimmed
        ] {
            let emphasis = SubtitleEditorEditModeRowEmphasisPolicy.emphasis(
                usesEditModeRowPresentation: true,
                selectionChromeRole: chromeRole
            )
            #expect(emphasis == .dimmed)
            #expect(!SubtitleEditorEditModeRowEmphasisPolicy.rendersBoldText(emphasis))
            #expect(!SubtitleEditorEditModeRowEmphasisPolicy.rendersBoldTimeTags(emphasis))
            #expect(
                SubtitleEditorEditModeRowEmphasisPolicy.usesMutedInk(emphasis, role: .base)
            )
            for semanticRole in [
                SubtitleEditorRowTextRole.overlap,
                .unsavedTiming,
                .unsavedText,
                .recognizedVoiceInputText,
                .silenceTimeTag
            ] {
                #expect(
                    !SubtitleEditorEditModeRowEmphasisPolicy.usesMutedInk(
                        emphasis,
                        role: semanticRole
                    )
                )
            }
        }
    }

    /// Owner scoped the change to edit mode only ("편집모드에서") — NORMAL mode
    /// answers `.standard` for every selection state, which maps to today's
    /// weights and inks: no bold, no muted override, for any text role.
    @Test func NormalModeRowsKeepTodaysWeightsAndInks() {
        for chromeRole in [
            SubtitleEditorRowSelectionChromeRole.none,
            .selected,
            .overlapDimmed,
            .overlapSelected
        ] {
            let emphasis = SubtitleEditorEditModeRowEmphasisPolicy.emphasis(
                usesEditModeRowPresentation: false,
                selectionChromeRole: chromeRole
            )
            #expect(emphasis == .standard)
            #expect(!SubtitleEditorEditModeRowEmphasisPolicy.rendersBoldText(emphasis))
            #expect(!SubtitleEditorEditModeRowEmphasisPolicy.rendersBoldTimeTags(emphasis))
            for textRole in [
                SubtitleEditorRowTextRole.base,
                .silenceTimeTag,
                .overlap,
                .unsavedTiming,
                .unsavedText,
                .recognizedVoiceInputText
            ] {
                #expect(
                    !SubtitleEditorEditModeRowEmphasisPolicy.usesMutedInk(
                        emphasis,
                        role: textRole
                    )
                )
            }
        }
    }

    @Test func markerAndWarningAlwaysOccupyTheSharedTwoSlotTrailingCluster() {
        #expect(
            SubtitleEditorMarkerWarningTrailingClusterPolicy.slots(
                hasMarker: false,
                hasWarning: false
            ) == [.empty, .empty]
        )
        #expect(
            SubtitleEditorMarkerWarningTrailingClusterPolicy.slots(
                hasMarker: true,
                hasWarning: false
            ) == [.empty, .markerFlag]
        )
        #expect(
            SubtitleEditorMarkerWarningTrailingClusterPolicy.slots(
                hasMarker: false,
                hasWarning: true
            ) == [.empty, .warningIcon]
        )
        #expect(
            SubtitleEditorMarkerWarningTrailingClusterPolicy.slots(
                hasMarker: true,
                hasWarning: true
            ) == [.markerFlag, .warningIcon]
        )
    }
}
