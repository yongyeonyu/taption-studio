import Combine
import Foundation
import Testing
import UIKit
@testable import Taption

/// B-3 surface parity, item #9b — owner (07-29) decided the trailing anchor
/// wins. These tests pin the NEW contract on both surfaces and reject the old
/// shapes so the mismatch cannot come back:
///
/// * shipping SwiftUI row (`SubtitleEditorRowComponents.swift`)
/// * retained scrub transcript (`SubtitleEditorScrubTranscriptSurface.swift`)
///
/// Order in both: marker flag → warning triangle → Del.
///
/// Owner (07-29) 3 — "자막로그가 팝업으로 빠졌으니 자막을 더 길게 표시해" — took
/// the edit-log column out of the trailing lane on BOTH surfaces. It renders in
/// the highlight popup instead, and its width went back to the subtitle text.
/// Both surfaces have to drop it together: dropping it on one only would
/// re-open mismatch #9b in reverse, where a drag release makes the label appear
/// out of nowhere.
struct SubtitleEditorSurfaceTrailingLaneParityTests {
    @Test func ShippingRowDrawsMarkerThenWarningThenDeleteInTheTrailingLane() throws {
        let rowSource = try sourceText("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let row = try sourceSlice(
            in: rowSource,
            from: "var subtitleRow: some View",
            to: "/// Owner P2/P4 + 07-17"
        )

        #expect(row.contains("markerFlagBadge"))
        #expect(row.contains("subtitleWarningTriangleButton"))
        #expect(
            sourceOrder(
                in: String(row),
                first: "markerFlagBadge",
                second: "subtitleWarningTriangleButton"
            )
        )
        // Stale assertion repaired 2026-08-04 (red at HEAD, unrelated to the
        // "+" work): the two glyphs stopped being written inline in the row
        // when the cluster moved into `markerWarningTrailingSlot(_:)`, so the
        // row body now names the SLOT builder ahead of the delete control and
        // the builder resolves which glyph the slot holds. Asserting
        // "subtitleWarningTriangleButton before SubtitleEditorCircularDelete-
        // Button" therefore measured file order inside a helper that is emitted
        // after the row, not the rendered trailing order.
        #expect(
            sourceOrder(
                in: String(row),
                first: "markerWarningTrailingSlot(slot)",
                second: "SubtitleEditorCircularDeleteButton"
            )
        )
        #expect(
            sourceOrder(
                in: String(row),
                first: "case .markerFlag:",
                second: "case .warningIcon:"
            )
        )
        // The rendered order itself is pure policy, so pin it directly.
        #expect(
            SubtitleEditorMarkerWarningTrailingClusterPolicy.slots(
                hasMarker: true,
                hasWarning: true
            ) == [.markerFlag, .warningIcon]
        )
        #expect(
            SubtitleEditorRowTrailingLanePolicy.elements(
                hasMarker: true,
                hasWarning: true,
                hasSourceLabel: false
            ) == [.markerFlag, .warningIcon, .deleteControl]
        )
    }

    /// Owner (07-29) 3: the row draws no edit-log column at all. Both the old
    /// inline-after-the-text shape and the 1-C fixed trailing column are
    /// rejected here, so neither can come back and re-narrow the text lane.
    @Test func ShippingRowNoLongerDrawsTheEditLogColumn() throws {
        let rowSource = try sourceText("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let row = try sourceSlice(
            in: rowSource,
            from: "var subtitleRow: some View",
            to: "/// Owner P2/P4 + 07-17"
        )

        #expect(!row.contains("SubtitleEditLogDisplayPolicy.displayText("))
        #expect(!row.contains("subtitleSourceLabelView"))
        #expect(!row.contains("subtitleSourceLabelText"))
    }

    @Test func ShippingRowGivesTheSourceLabelAFixedRightAlignedColumn() throws {
        let rowSource = try sourceText("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let label = try sourceSlice(
            in: rowSource,
            from: "var subtitleSourceLabelView: some View",
            to: "var rendersHighlightFullTextOverlay"
        )

        #expect(label.contains("SubtitleEditorPanelLayoutMetrics.subtitleSourceLabelColumnWidth"))
        #expect(label.contains("alignment: .trailing"))
        // A flexible `maxWidth` would let the column move again.
        #expect(!label.contains("maxWidth: 120"))
    }

    @Test func ScrubSurfaceDrawsTheSameTrailingOrderAsTheShippingRow() throws {
        let scrubSource = try sourceText(
            "Taption/UI/Release/SubtitleEditorScrubTranscriptSurface.swift"
        )
        let draw = try sourceSlice(
            in: scrubSource,
            from: "var trailingX = deleteFrame.minX",
            to: "if presentation.gapPrimaryActionText == nil"
        )

        // Drawn right-to-left, so the source order is the reverse of the
        // visual order: warning, then marker.
        #expect(
            sourceOrder(
                in: String(draw),
                first: "presentation.warningColor",
                second: "presentation.markerColor"
            )
        )
        // Owner (07-29) 3: the edit-log column is gone from this surface too,
        // so the scrub surface and the shipping row still end on the same
        // trailing geometry and a drag release cannot make a label appear.
        #expect(!draw.contains("presentation.editLogText"))
        #expect(
            !draw.contains("SubtitleEditorPanelLayoutMetrics.subtitleSourceLabelColumnWidth")
        )
    }

    @Test func BothSurfacesShareOneTrailingLaneSpacingConstant() throws {
        let scrubSource = try sourceText(
            "Taption/UI/Release/SubtitleEditorScrubTranscriptSurface.swift"
        )
        #expect(
            scrubSource.contains("SubtitleEditorRowTrailingLanePolicy.elementSpacing")
        )
        // Stale assertion repaired 2026-08-04 (red at HEAD, unrelated to the
        // "+" work): owner 2026-07-31 halved the marker/warning/delete gaps to
        // win back subtitle text width, so the trailing lane is deliberately
        // HALF the row's lane spacing. The contract that matters is that both
        // surfaces read the one trailing constant, and that it stays the
        // documented half.
        #expect(
            SubtitleEditorRowTrailingLanePolicy.elementSpacing * 2
                == SubtitleEditorPanelLayoutMetrics.rowLaneSpacing
        )

        let rowSource = try sourceText("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let row = try sourceSlice(
            in: rowSource,
            from: "var subtitleRow: some View",
            to: "/// Owner P2/P4 + 07-17"
        )
        #expect(row.contains("spacing: SubtitleEditorPanelLayoutMetrics.rowLaneSpacing"))
        #expect(row.contains("spacing: SubtitleEditorRowTrailingLanePolicy.elementSpacing"))
        // The silence row's trailing cluster reads the same constant, so the
        // gap row and the subtitle row cannot drift apart.
        let silenceRow = try sourceSlice(
            in: rowSource,
            from: "var silenceRow: some View",
            to: "var subtitleTimeTagButton: some View"
        )
        #expect(
            silenceRow.contains("spacing: SubtitleEditorRowTrailingLanePolicy.elementSpacing")
        )
    }

    /// 1-C(5): the 1-B in-place overlay repeats the same trailing group, so
    /// the overlay and the row underneath cannot read as two layouts.
    @Test func HighlightOverlayRepeatsTheSameTrailingGroup() throws {
        let rowSource = try sourceText("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let overlay = try sourceSlice(
            in: rowSource,
            from: "var subtitleHighlightFullTextOverlay: some View",
            to: "var subtitleHighlightFullTextOverlayBackground"
        )

        #expect(overlay.contains("subtitleWarningTriangleIcon"))
        // Owner (07-29) 3: the popup is where the edit log lives now, and it
        // reuses the row's own column definition rather than a second copy.
        #expect(overlay.contains("subtitleSourceLabelView"))
        #expect(
            sourceOrder(
                in: String(overlay),
                first: "subtitleWarningTriangleIcon",
                second: "subtitleSourceLabelView"
            )
        )
        #expect(overlay.contains("allowsHitTesting(false)"))
    }

    /// Promotion (owner 07-29): the scrub surface renders in edit mode too, so
    /// its time cells forward the panel's own mode flag through the shared
    /// policy — never a hardcoded normal-mode override. Both surfaces resolve
    /// the same cells (start-only in edit mode per 1-A) from one call.
    @Test func ScrubSurfacePresentationForwardsThePanelTimeTagMode() throws {
        let panelSource = try sourceText("Taption/UI/Release/SubtitleEditorPanelView.swift")
        let presentation = try sourceSlice(
            in: panelSource,
            from: "private func scrubTranscriptRowPresentation",
            to: "let visibleTimeCellCount"
        )

        #expect(
            presentation.contains(
                "usesEditModeRowPresentation: usesEditModeRowPresentation"
            )
        )
        #expect(!presentation.contains("usesEditModeRowPresentation: false"))
        #expect(presentation.contains("settingsShowsStart:"))
        #expect(presentation.contains("settingsShowsEnd:"))
    }

    /// 1-F(1) + owner (07-29, build 667): the subtitle editor filename still
    /// takes its numbers from the shared typography token — now via the +2pt
    /// subtitle-editor derivation — and the video player's filename still
    /// renders at the unmodified base values.
    @Test func EditorAndVideoFilenamesShareOneTypographyContract() throws {
        let panelSource = try sourceText("Taption/UI/Release/SubtitleEditorPanelView.swift")
        let metadata = try sourceSlice(
            in: panelSource,
            from: "private var subtitleEditorMetadata: some View",
            to: "@ViewBuilder"
        )

        #expect(metadata.contains("EditorSourceTitleTypography.subtitleEditorFilenameFontSize"))
        #expect(
            metadata.contains(
                "EditorSourceTitleTypography.subtitleEditorFilenameMinimumScaleFactor"
            )
        )
        #expect(metadata.contains("EditorSourceTitleTypography.filenamePrimaryTextOpacity"))
        // The label is centered in the rail band; the old lift is still gone and
        // the old bottom-attach padding is retired.
        #expect(metadata.contains("subtitleFilenameBandHeight"))
        #expect(metadata.contains("alignment: .center"))
        #expect(!metadata.contains("menuRailVerticalOffset"))
        #expect(!metadata.contains("subtitleFilenameTopPadding"))
        // "잘리지 않고 전체가 나오게": no fixed 220pt box, and the trailing action
        // rail is what bounds the label instead.
        #expect(!metadata.contains("maxWidth: 220"))
        #expect(metadata.contains("maxWidth: .infinity"))
        #expect(metadata.contains("subtitleFilenameTrailingReservation"))

        let videoSource = try sourceText(
            "Taption/UI/Release/VideoPlayerPanelOverlays.swift"
        )
        let videoTitle = try sourceSlice(
            in: videoSource,
            from: "if !resolvedTitleText.isEmpty {",
            to: "label.video.filename"
        )
        #expect(
            videoTitle.contains(
                "size: \(Int(EditorSourceTitleTypography.filenameFontSize)), weight: .bold"
            )
        )
        #expect(
            videoTitle.contains(
                "minimumScaleFactor(\(EditorSourceTitleTypography.filenameMinimumScaleFactor))"
            )
        )
    }

    /// Task 2: the project browser card keeps a symmetric outer margin so the
    /// thumbnail strip and the title stop clipping at the sheet edge, and the
    /// title still truncates rather than wrapping.
    @Test func ProjectBrowserCardKeepsSymmetricHorizontalMargins() throws {
        #expect(ProjectBrowserCardMetrics.rowOuterHorizontalMargin > 0)
        #expect(
            ProjectBrowserCardMetrics.cardHorizontalPadding
                > ProjectBrowserCardMetrics.rowOuterHorizontalMargin
        )

        let homeSource = try sourceText("Taption/UI/Common/SharedEditorHomeViews.swift")
        #expect(
            homeSource.contains("leading: ProjectBrowserCardMetrics.rowOuterHorizontalMargin")
        )
        #expect(
            homeSource.contains("trailing: ProjectBrowserCardMetrics.rowOuterHorizontalMargin")
        )
        #expect(!homeSource.contains("EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0)"))

        let card = try sourceSlice(
            in: homeSource,
            from: "private func entryRowLabel",
            to: "private func metadataLine"
        )
        #expect(card.contains(".lineLimit(1)"))
        #expect(card.contains(".truncationMode(.middle)"))
        #expect(card.contains("ProjectBrowserCardMetrics.cardHorizontalPadding"))
    }

    // MARK: - Owner 2026-08-04 #5 + #6 — the silence row's red "+"

    /// #6 "'+'를 경고 아이콘과 같은 위치로 이동": one enum owns the column, and it
    /// IS the warning triangle's reserved column and the cluster's own lane
    /// spacing — not a second pair of literals that could drift.
    @Test func SilenceAddControlSlotIsTheWarningIconColumn() {
        #expect(
            SubtitleEditorSilenceAddControlSlot.columnWidth
                == SubtitleEditorRowWarningPresentation.reservedWidth
        )
        #expect(
            SubtitleEditorSilenceAddControlSlot.spacingToDeleteControl
                == SubtitleEditorRowTrailingLanePolicy.elementSpacing
        )
        #expect(
            SubtitleEditorSilenceAddControlSlot.hitTargetSize
                == SubtitleEditorDeleteControlVisualContract.hitTargetSize
        )
        #expect(
            SubtitleEditorSilenceAddControlSlot.visualDiameter
                == SubtitleEditorDeleteControlVisualContract.visualDiameter
        )
    }

    /// #5 root cause: the promoted retained transcript paints the "+" and the
    /// shipping SwiftUI row owns the only button that can fire, so the two have
    /// to resolve the SAME rectangle. This recomputes the retained surface's
    /// own trailing-lane arithmetic (delete frame → 8pt gap → 14pt slot) and
    /// requires the shared slot to land exactly there.
    @Test func BothSurfacesResolveTheSameSilenceAddColumn() {
        let rowHeight: CGFloat = 34
        let rowWidth: CGFloat = 420
        let deleteSize = SubtitleEditorDeleteControlVisualContract.hitTargetSize
        let deleteFrame = CGRect(
            x: rowWidth
                - SubtitleEditorPanelLayoutMetrics.rowContentTrailingPadding
                - 2
                - deleteSize,
            y: (rowHeight - deleteSize) / 2,
            width: deleteSize,
            height: deleteSize
        )

        // The retained surface walks the fixed two-slot cluster right to left;
        // the warning slot is the first one it reaches.
        var trailingX = deleteFrame.minX
            - SubtitleEditorRowTrailingLanePolicy.elementSpacing
        trailingX -= SubtitleEditorRowWarningPresentation.reservedWidth
        let drawnWarningSlotX = trailingX

        let slot = SubtitleEditorSilenceAddControlSlot.columnFrame(
            deleteControlFrame: deleteFrame
        )
        #expect(abs(slot.minX - drawnWarningSlotX) < 0.001)
        #expect(slot.width == SubtitleEditorRowWarningPresentation.reservedWidth)
        #expect(abs(slot.midY - deleteFrame.midY) < 0.001)
    }

    /// The finger target is the delete control's 28pt square centered on the
    /// 14pt column, so it fully covers the painted circle and still clears the
    /// 8pt lane gap on both sides — no overlap with "x" and none with the
    /// marker slot.
    @Test func SilenceAddHitTargetCoversThePaintedGlyphWithoutTouchingItsNeighbours() {
        let deleteFrame = CGRect(x: 300, y: 3, width: 28, height: 28)
        let column = SubtitleEditorSilenceAddControlSlot.columnFrame(
            deleteControlFrame: deleteFrame
        )
        let painted = SubtitleEditorSilenceAddControlSlot.visualFrame(
            inColumn: column
        )
        let hitTarget = CGRect(
            x: column.midX - SubtitleEditorSilenceAddControlSlot.hitTargetSize / 2,
            y: column.midY - SubtitleEditorSilenceAddControlSlot.hitTargetSize / 2,
            width: SubtitleEditorSilenceAddControlSlot.hitTargetSize,
            height: SubtitleEditorSilenceAddControlSlot.hitTargetSize
        )

        #expect(hitTarget.contains(painted))
        #expect(hitTarget.maxX < deleteFrame.minX)
        let markerSlotMaxX = column.minX
            - SubtitleEditorSilenceAddControlSlot.spacingToDeleteControl
        #expect(hitTarget.minX > markerSlotMaxX)
    }

    /// Both bodies are pinned to the shared slot, and the shapes that made the
    /// control unreachable are rejected: the row's old `HStack(spacing: 2)`
    /// pair beside "x", and the retained surface's old "draw it at the leading
    /// edge of the free text lane".
    @Test func SilenceRowAndScrubSurfaceReadTheSharedAddSlot() throws {
        let rowSource = try sourceText("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let silenceRow = try sourceSlice(
            in: rowSource,
            from: "var silenceRow: some View",
            to: "var subtitleTimeTagButton: some View"
        )

        #expect(
            silenceRow.contains(
                "spacing: SubtitleEditorRowTrailingLanePolicy.elementSpacing"
            )
        )
        #expect(
            silenceRow.contains("SubtitleEditorSilenceAddControlSlot.columnWidth")
        )
        #expect(silenceRow.contains("SubtitleEditorCircularAddButton"))
        #expect(
            sourceOrder(
                in: String(silenceRow),
                first: "SubtitleEditorCircularAddButton",
                second: "SubtitleEditorCircularDeleteButton"
            )
        )
        #expect(!silenceRow.contains("HStack(spacing: 2)"))

        let addButton = try sourceSlice(
            in: rowSource,
            from: "private struct SubtitleEditorCircularAddButton",
            to: "private struct SubtitleEditorCircularDeleteButton"
        )
        #expect(
            addButton.contains(
                ".frame(width: SubtitleEditorSilenceAddControlSlot.columnWidth)"
            )
        )
        #expect(addButton.contains("SubtitleEditorSilenceAddControlSlot.hitTargetSize"))

        let scrubSource = try sourceText(
            "Taption/UI/Release/SubtitleEditorScrubTranscriptSurface.swift"
        )
        #expect(
            scrubSource.contains(
                "SubtitleEditorSilenceAddControlSlot.columnFrame("
            )
        )
        #expect(!scrubSource.contains("availableFrame.maxX - diameter"))
    }

    /// #5 acceptance: one tap must produce the placeholder subtitle through the
    /// canonical document path — same commit, same undo entry, same frame range
    /// as the silence it replaces. The row's action closure is
    /// `onAddSubtitleFromSilenceSegment`, which `ContentView` binds to exactly
    /// this method.
    @MainActor
    @Test func SilenceAddActionCommitsThePlaceholderSubtitleOnce() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 6,
            currentFrame: 0,
            totalFrames: 180,
            fps: 30,
            resolution: .zero,
            sourceName: "silence-add-row.mp4"
        )
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Second")
        model.subtitles = [first, second]
        _ = model.timelineDerivedState()

        guard let gap = model.timelineSubtitles.first(where: { $0.isGap }) else {
            Issue.record("Expected a generated silence gap between subtitles.")
            return
        }
        let fps = model.videoState.normalizedFPS
        let gapStartFrame = FrameClockSync.frame(for: gap.start, fps: fps, mode: .nearest)
        let gapEndFrame = FrameClockSync.frame(for: gap.end, fps: fps, mode: .nearest)

        var publishCount = 0
        let cancellable = model.$subtitles.dropFirst().sink { _ in publishCount += 1 }

        let createdID = model.addSubtitleFromSilenceSegment(gap)

        withExtendedLifetime(cancellable) {
            // One document commit for one tap.
            #expect(publishCount == 1)
            let created = model.subtitles.first { $0.id == createdID }
            #expect(created != nil)
            // Placeholder text, real subtitle, and the silence's own frames.
            #expect(created?.isGap == false)
            #expect(created?.text == AppUIStrings.newSubtitleText)
            #expect(
                created.map {
                    FrameClockSync.frame(for: $0.start, fps: fps, mode: .nearest)
                } == gapStartFrame
            )
            #expect(
                created.map {
                    FrameClockSync.frame(for: $0.end, fps: fps, mode: .nearest)
                } == gapEndFrame
            )
            // Visible in the editor list AND the timeline lane projection.
            #expect(model.selectedSubtitleID == createdID)
            if let createdID {
                #expect(
                    model.timelineDerivedState()
                        .displayedSubtitleFrameIndex.segment(id: createdID) != nil
                )
            }
            // Undoable in one step.
            #expect(model.canUndoSubtitleEdit)
            model.undoSubtitleEdit()
            #expect(model.subtitles.count == 2)
            #expect(!model.subtitles.contains { $0.id == createdID })
        }
    }

    // MARK: - Owner 2026-08-04 #8 — white-theme subtitle editor scroll chrome

    /// The scrollbar groove was a raw near-black channel triple in the view's
    /// initializer, so a light theme still painted a black bar down the
    /// editor's trailing edge. It reads the palette now, and the literal is
    /// rejected so it cannot come back.
    @Test func SubtitleEditorScrollbarTrackIsPaletteRouted() throws {
        let source = try sourceText(
            "Taption/UI/Release/SubtitleEditorViewportAndScrollSupport.swift"
        )
        #expect(source.contains("palette.surfaceRecessed"))
        #expect(source.contains("SubtitleEditorScrollbarView.trackColor("))
        #expect(!source.contains("red: 17 / 255"))
        #expect(!source.contains("blue: 28 / 255"))
    }

    /// Every theme renders its own tone: a light theme's groove is light, and
    /// the dark default stays a carved-in near-black.
    @MainActor
    @Test func ScrollbarTrackToneFollowsEachThemeAppearance() throws {
        for theme in EditorAccentTheme.lightThemes {
            let brightness = try Self.brightness(
                of: SubtitleEditorScrollbarView.trackColor(
                    palette: EditorChromePalette(
                        isWhiteModeEnabled: true,
                        accentTheme: theme
                    )
                )
            )
            #expect(
                brightness > 0.7,
                "\(theme.rawValue) scrollbar track is not a light tone (\(brightness))"
            )
        }

        for theme in EditorAccentTheme.darkThemes {
            let brightness = try Self.brightness(
                of: SubtitleEditorScrollbarView.trackColor(
                    palette: EditorChromePalette(
                        isWhiteModeEnabled: false,
                        accentTheme: theme
                    )
                )
            )
            #expect(
                brightness < 0.2,
                "\(theme.rawValue) scrollbar track stopped being near-black (\(brightness))"
            )
        }
    }

    @MainActor
    private static func brightness(of color: UIColor) throws -> CGFloat {
        let resolved = color.resolvedColor(
            with: UITraitCollection(userInterfaceStyle: .light)
        )
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        #expect(resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha))
        return 0.299 * red + 0.587 * green + 0.114 * blue
    }

    // MARK: - Owner 2026-08-04 #10/#11/#12 — the row speaker picker

    /// #10: the "화자" title row is gone, and the space it held is not left
    /// behind — the card keeps one symmetric vertical padding instead.
    @Test func SpeakerPickerHasNoTitleRow() throws {
        let rowSource = try sourceText("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let picker = try sourceSlice(
            in: rowSource,
            from: "struct SubtitleRowSpeakerPickerView: View",
            to: "struct SubtitleEditorRowContextMenuModifier"
        )

        #expect(!picker.contains("AppUIStrings.speakerMenuTitle"))
        #expect(
            picker.contains(
                ".padding(.vertical, SubtitleEditorSpeakerPickerHitTargetMetrics.cardVerticalPadding)"
            )
        )
        #expect(!picker.contains(".padding(.bottom, 8)"))
        #expect(!picker.contains(".padding(.top, 10)"))
    }

    @Test func SpeakerPickerAvatarUsesTheSavedProjectShapeAndBorderStyle() throws {
        let rowSource = try sourceText("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let picker = try sourceSlice(
            in: rowSource,
            from: "struct SubtitleRowSpeakerPickerView: View",
            to: "struct SubtitleEditorRowContextMenuModifier"
        )

        #expect(picker.contains("let normalizedSettings = subtitleStyleSettings?.normalized"))
        #expect(picker.contains("speakerAvatarCropMode(for: slotIndex)"))
        #expect(picker.contains("speakerAvatarBorderStyle("))
        #expect(picker.contains("speakerAvatarBorderColorHex(for: slotIndex)"))
        #expect(picker.contains("cropMode: avatarCropMode"))
        #expect(picker.contains("avatarCropMode != .none && avatarBorderStyle.isVisible"))
        #expect(!picker.contains("cropMode: .circle"))
        #expect(!picker.contains("showsBorder: true"))
    }

    @Test func SpeakerBadgeAndRetainedTranscriptUseSavedAvatarBorderStyle() throws {
        let rowSource = try sourceText("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let badge = try sourceSlice(
            in: rowSource,
            from: "struct SubtitleRowSpeakerBadgeButton: View",
            to: "struct SubtitleRowSpeakerPickerView: View"
        )
        let panelSource = try sourceText("Taption/UI/Release/SubtitleEditorPanelView.swift")
        let scrubSource = try sourceText(
            "Taption/UI/Release/SubtitleEditorScrubTranscriptSurface.swift"
        )

        #expect(badge.contains("speakerAvatarBorderStyle("))
        #expect(badge.contains("speakerAvatarBorderColorHex("))
        #expect(badge.contains("showsBorder: avatarCropMode != .none"))
        #expect(!badge.contains("showsBorder: false"))
        #expect(panelSource.contains("avatarBorderStyle: avatarBorderStyle"))
        #expect(panelSource.contains("avatarBorderColor: slotIndex.map"))
        #expect(scrubSource.contains("drawSpeakerAvatarBorder("))
        #expect(scrubSource.contains("case .dashed:"))
        #expect(scrubSource.contains("case .dotted:"))
        #expect(scrubSource.contains("context.strokeEllipse(in: borderFrame)"))
        #expect(scrubSource.contains("roundedRect: borderFrame"))
    }

    /// #11: the badge trigger and every option row take their touch margin from
    /// one metric set, and the option rows abut so no dead band sits between two
    /// adjacent targets.
    @Test func SpeakerPickerHitTargetsUseOneSharedMetricSet() throws {
        #expect(SubtitleEditorSpeakerPickerHitTargetMetrics.badgeHitInset > 0)
        #expect(SubtitleEditorSpeakerPickerHitTargetMetrics.optionRowSpacing == 0)
        // 20pt of content + this padding on both edges must clear a 40pt row.
        #expect(
            20 + SubtitleEditorSpeakerPickerHitTargetMetrics.optionRowVerticalPadding * 2
                >= 40
        )

        // A single-badge row takes the full inset; a stacked row can only take
        // back half the line spacing, so two badges never claim one point.
        let lineSpacing = SubtitleEditorPanelLayoutMetrics.subtitleLineSpacing
        #expect(
            SubtitleEditorSpeakerPickerHitTargetMetrics.badgeVerticalHitInset(
                lineCount: 1,
                lineSpacing: lineSpacing
            ) == SubtitleEditorSpeakerPickerHitTargetMetrics.badgeHitInset
        )
        #expect(
            SubtitleEditorSpeakerPickerHitTargetMetrics.badgeVerticalHitInset(
                lineCount: 3,
                lineSpacing: lineSpacing
            ) * 2 <= lineSpacing
        )

        let rowSource = try sourceText("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let badge = try sourceSlice(
            in: rowSource,
            from: "struct SubtitleRowSpeakerBadgeButton: View",
            to: "struct SubtitleRowSpeakerPickerView: View"
        )
        // Grow the target, keep the layout: the negated insets restore the
        // badge's own footprint so the lane geometry is untouched.
        #expect(badge.contains(".padding(badgeHitInsets)"))
        #expect(badge.contains(".padding(badgeHitInsets.negated)"))
        #expect(badge.contains("SubtitleEditorSpeakerPickerHitTargetMetrics"))
        #expect(badge.contains(".badgeVerticalHitInset("))
        #expect(badge.contains("lineCount: lineCount"))
        #expect(
            sourceOrder(
                in: String(badge),
                first: ".padding(badgeHitInsets)",
                second: ".contentShape(Rectangle())"
            )
        )

        let picker = try sourceSlice(
            in: rowSource,
            from: "struct SubtitleRowSpeakerPickerView: View",
            to: "struct SubtitleEditorRowContextMenuModifier"
        )
        #expect(
            picker.contains(
                "SubtitleEditorSpeakerPickerHitTargetMetrics.optionRowVerticalPadding"
            )
        )
        #expect(
            picker.contains(
                "spacing: SubtitleEditorSpeakerPickerHitTargetMetrics.optionRowSpacing"
            )
        )
        #expect(!picker.contains(".padding(.vertical, 6)"))
    }

    /// #12: the tap's own main-actor turn writes the presentation state — no
    /// async hop between the handler and `presented = true` — and the write
    /// carries a transaction that disables the popover's present animation, so
    /// the card is up on the next display frame instead of easing in.
    @Test func SpeakerPickerPresentsSynchronouslyAndUnanimated() throws {
        let rowSource = try sourceText("Taption/UI/Release/SubtitleEditorRowComponents.swift")
        let action = try sourceSlice(
            in: rowSource,
            from: "func speakerBadge(lineIndex: Int, speakerID: String?)",
            to: ".taptionPopupMenu("
        )

        #expect(action.contains("transaction.disablesAnimations = true"))
        #expect(action.contains("withTransaction(transaction)"))
        #expect(action.contains("speakerPickerLineIndex = lineIndex"))
        // A dispatch here would move the write off the input frame.
        #expect(!action.contains("DispatchQueue"))
        #expect(!action.contains("Task {"))
    }

    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }

    private func sourceSlice(
        in source: String,
        from startNeedle: String,
        to endNeedle: String
    ) throws -> Substring {
        let start = try #require(source.range(of: startNeedle))
        let end = try #require(
            source.range(of: endNeedle, range: start.upperBound..<source.endIndex)
        )
        return source[start.lowerBound..<end.lowerBound]
    }

    private func sourceOrder(in source: String, first: String, second: String) -> Bool {
        guard let firstRange = source.range(of: first),
              let secondRange = source.range(
                of: second,
                range: firstRange.upperBound..<source.endIndex
              ) else {
            return false
        }
        return firstRange.lowerBound < secondRange.lowerBound
    }
}
