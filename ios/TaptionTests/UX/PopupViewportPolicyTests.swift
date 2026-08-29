import CoreGraphics
import Testing
@testable import Taption

struct PopupViewportPolicyTests {
    @Test func primaryEditorPopupsShareOneStableOuterSizePerLayoutClass() {
        #expect(
            PopupViewportPolicy.primaryEditorPreferredSize(compact: false)
                == CGSize(width: 720, height: 640)
        )
        #expect(
            PopupViewportPolicy.primaryEditorPreferredSize(compact: true)
                == CGSize(width: 390, height: 638)
        )
        #expect(
            PopupViewportPolicy.primaryEditorPanelSize(
                compact: false,
                viewport: CGSize(width: 1_366, height: 1_024)
            ) == CGSize(width: 720, height: 640)
        )
        #expect(
            PopupViewportPolicy.primaryEditorPanelSize(
                compact: true,
                viewport: CGSize(width: 393, height: 852)
            ) == CGSize(width: 369, height: 638)
        )
    }

    @Test func primaryEditorLayoutResolvesOneSharedRegularAndCompactContract() {
        let regular = PopupViewportPolicy.primaryEditorLayout(
            compact: false,
            viewport: CGSize(width: 1_366, height: 1_024)
        )
        #expect(regular.preferredSize == CGSize(width: 720, height: 640))
        #expect(regular.panelSize == regular.preferredSize)
        #expect(!regular.isViewportConstrained)
        #expect(regular.panelInset == 14)
        #expect(regular.stackSpacing == 8)
        #expect(regular.headerHeight == TaptionControlMetrics.minimumTouchTargetHeight)
        #expect(regular.footerControlHeight == TaptionControlMetrics.minimumTouchTargetHeight)
        #expect(regular.footerSupplementalInset == 0)

        let compact = PopupViewportPolicy.primaryEditorLayout(
            compact: true,
            viewport: CGSize(width: 393, height: 852)
        )
        #expect(compact.preferredSize == CGSize(width: 390, height: 638))
        #expect(compact.panelSize == CGSize(width: 369, height: 638))
        #expect(compact.isViewportConstrained)
        #expect(compact.panelInset == 8)
        #expect(compact.stackSpacing == 4)
        #expect(compact.footerSupplementalInset == 6)
        #expect(compact.flexibleContentHeight(preferred: 366) == 334)
    }

    @Test func chapterPopupUsesTheSharedPrimaryLayoutAndScrollableList() throws {
        let chapterSource = try sourceText(
            "Taption/UI/Release/ChapterNavigationListPanelView.swift"
        )

        #expect(chapterSource.contains("PopupViewportPolicy.primaryEditorLayout("))
        #expect(chapterSource.contains("ScrollView {"))
        #expect(chapterSource.contains("width: layout.panelSize.width"))
        #expect(chapterSource.contains("height: layout.panelSize.height"))
        #expect(chapterSource.contains("alignment: .center"))
    }

    @Test func subtitleTimePopupUsesItsContentFittedPanelAndCenter() throws {
        let source = try sourceText(
            "Taption/UI/Release/TouchWidgetPopupViews.swift"
        )
        let start = try #require(
            source.range(of: "struct SubtitleTimeEditPopupView: View")?.lowerBound
        )
        let end = try #require(
            source[start...].range(of: "private func displayFormatButton(")?.lowerBound
        )
        let popup = String(source[start..<end])

        #expect(popup.contains("PopupViewportPolicy.subtitleTimeEditLayout("))
        #expect(popup.contains("width: layout.panelSize.width"))
        #expect(popup.contains("height: layout.panelSize.height"))
        #expect(popup.contains("alignment: .center"))
        #expect(popup.contains("layout.usesVerticalEditorRows"))
        #expect(popup.contains("ScrollView(.vertical"))
        #expect(
            popup.range(of: ".contentShape(Rectangle())")!.lowerBound
                < popup.range(of: ".frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)")!.lowerBound
        )
    }

    @Test func subtitleTimePopupUsesCompactContentFittedSizesAndStacksWhenNeeded() {
        #expect(
            PopupViewportPolicy.subtitleTimeEditPreferredSize(compact: false)
                == CGSize(width: 520, height: 520)
        )
        #expect(
            PopupViewportPolicy.subtitleTimeEditPreferredSize(compact: true)
                == CGSize(width: 390, height: 620)
        )

        let regular = PopupViewportPolicy.subtitleTimeEditLayout(
            compact: false,
            viewport: CGSize(width: 1_366, height: 1_024)
        )
        #expect(regular.panelSize == CGSize(width: 520, height: 520))
        #expect(!regular.usesVerticalEditorRows)
        #expect(!regular.contentScrolls)

        let narrow = PopupViewportPolicy.subtitleTimeEditLayout(
            compact: false,
            viewport: CGSize(width: 500, height: 1_024)
        )
        #expect(narrow.panelSize.width == 476)
        #expect(narrow.usesVerticalEditorRows)

        let compact = PopupViewportPolicy.subtitleTimeEditLayout(
            compact: true,
            viewport: CGSize(width: 393, height: 852)
        )
        #expect(compact.panelSize == CGSize(width: 369, height: 620))
        #expect(compact.usesVerticalEditorRows)
    }

    @Test func subtitleTimeFormatControlsUseOneRoundedShapeForFillAndOutline() throws {
        let source = try sourceText(
            "Taption/UI/Release/TouchWidgetPopupViews.swift"
        )
        let start = try #require(
            source.range(of: "private func displayFormatButton(")?.lowerBound
        )
        let end = try #require(
            source[start...].range(of: "private func switchDisplayFormat(")?.lowerBound
        )
        let button = String(source[start..<end])

        #expect(
            button.components(separatedBy: "RoundedRectangle(").count - 1 == 2
        )
        #expect(!button.contains("Rectangle()"))
        #expect(button.contains("cornerRadius: TaptionDesignMetrics.controlCornerRadius"))
        #expect(button.contains("editorInterfaceSettings.palette.accentPrimary.opacity(0.45)"))
        #expect(button.contains("lineWidth: 1"))
    }

    @Test func subtitleTimeClockRowsRemoveSignButtonsButKeepSignedCrossZeroMath() throws {
        let source = try sourceText(
            "Taption/UI/Release/TouchWidgetPopupViews.swift"
        )
        let rowStart = try #require(
            source.range(of: "private func timeEditRow(")?.lowerBound
        )
        let rowEnd = try #require(
            source[rowStart...].range(of: "private func timeStepperField(")?.lowerBound
        )
        let row = String(source[rowStart..<rowEnd])
        let stepperStart = rowEnd
        let stepperEnd = try #require(
            source[stepperStart...].range(of: "private func apply()")?.lowerBound
        )
        let stepper = String(source[stepperStart..<stepperEnd])
        let callStart = try #require(
            source.range(of: "private var timeEditorRows: some View")?.lowerBound
        )
        let callEnd = try #require(
            source[callStart...].range(of: "private func displayFormatButton(")?.lowerBound
        )
        let calls = String(source[callStart..<callEnd])

        #expect(!row.contains("Button {"))
        #expect(!row.contains("isNegative"))
        #expect(!row.contains("accessibilityValue"))
        #expect(!calls.contains("isNegative:"))
        #expect(row.contains("valueText: Binding<String>"))
        #expect(stepper.contains("systemName: \"minus\""))
        #expect(stepper.contains("systemName: \"plus\""))

        #expect(source.contains("private func currentStartTimeCentiseconds() -> Int"))
        #expect(source.contains("private func currentEndTimeCentiseconds() -> Int"))
        #expect(source.contains("setStartComponents(fromSignedCentiseconds:"))
        #expect(source.contains("setEndComponents(fromSignedCentiseconds:"))
        #expect(!source.contains("startIsNegative"))
        #expect(!source.contains("endIsNegative"))
        #expect(source.contains("private static func filterClockInput("))
        #expect(source.contains("private var durationEditorRow: some View"))
        #expect(source.contains("private func applyDurationFrameValue("))
        #expect(source.contains("allowsSign: true"))
        #expect(source.contains("SubtitleTimeEditing.signedFrame("))
    }

    @Test func subtitleTimePopupScrimCancelsPreviewBeforeClosing() throws {
        let source = try sourceText(
            "Taption/UI/Release/EditorCanvasView+Popups.swift"
        )
        let cancelStart = try #require(
            source.range(of: "func cancelSubtitleTimeEditPopup()")?.lowerBound
        )
        let cancelEnd = try #require(
            source[cancelStart...].range(of: "func updateSubtitleSplitCursor(")?.lowerBound
        )
        let cancel = String(source[cancelStart..<cancelEnd])
        let hostStart = try #require(
            source.range(of: "if let draft = pendingSubtitleTimeEditDraft {")?.lowerBound
        )
        let hostEnd = try #require(
            source[hostStart...].range(of: "if let speakerSavePrompt")?.lowerBound
        )
        let host = String(source[hostStart..<hostEnd])

        #expect(cancel.contains("onCancelSubtitleTimingPreview()"))
        #expect(cancel.contains("pendingSubtitleTimeEditDraft = nil"))
        #expect(
            cancel.range(of: "onCancelSubtitleTimingPreview()")!.lowerBound
                < cancel.range(of: "pendingSubtitleTimeEditDraft = nil")!.lowerBound
        )
        #expect(!cancel.contains("undo"))
        #expect(!cancel.contains("save"))
        #expect(host.contains("editorInterfaceSettings.palette.overlayScrim"))
        #expect(host.contains(".onTapGesture(perform: cancelSubtitleTimeEditPopup)"))
    }

    @Test func preservesPreferredPanelOnLargeViewport() {
        #expect(
            PopupViewportPolicy.panelSize(
                preferred: CGSize(width: 620, height: 724),
                viewport: CGSize(width: 1_366, height: 1_024)
            ) == CGSize(width: 620, height: 724)
        )
    }

    @Test func clampsPanelInsidePhonePortraitAndLandscapeMargins() {
        #expect(
            PopupViewportPolicy.panelSize(
                preferred: CGSize(width: 390, height: 638),
                viewport: CGSize(width: 393, height: 852)
            ) == CGSize(width: 369, height: 638)
        )
        #expect(
            PopupViewportPolicy.panelSize(
                preferred: CGSize(width: 390, height: 638),
                viewport: CGSize(width: 852, height: 393)
            ) == CGSize(width: 390, height: 369)
        )
    }

    /// Owner ("편집모드에서 마커 추가 창이 키보드 때문에 가림. 위로 올려줘"): the
    /// marker popups place themselves with `taptionMarkerPopupKeyboardPlacement`,
    /// i.e. the card is clamped to `contentMaxSize.height` and centered on
    /// `availableRect`. Whatever the card wants to be, that placement has to
    /// leave it fully above the keyboard's top edge.
    @Test func markerPopupPlacementClearsTheEditModeKeyboard() {
        // iPad Pro 13 landscape with the edit-mode software keyboard up. The
        // editor canvas ignores the keyboard safe area while a text session is
        // live, so the popup container is the full canvas height.
        let policy = TouchWidgetPopupPlacementPolicy(
            containerSize: CGSize(width: 1_376, height: 1_032),
            keyboardHeight: 385
        )
        #expect(policy.isClampedByKeyboard)

        // Memo card, 플레이헤드 동작 card, and a card taller than the free area.
        for intrinsicCardHeight: CGFloat in [430, 520, 900] {
            let cardHeight = min(intrinsicCardHeight, policy.contentMaxSize.height)
            let card = CGRect(
                x: policy.availableRect.midX - 210,
                y: policy.availableRect.midY - cardHeight / 2,
                width: 420,
                height: cardHeight
            )
            #expect(card.minY >= 0)
            #expect(
                policy.separatedFromKeyboard(contentFrame: card),
                "Card of \(intrinsicCardHeight)pt still reaches the keyboard"
            )
        }
    }

    /// With no software keyboard the available rect is the whole container, so
    /// the resting placement is unchanged.
    @Test func markerPopupPlacementIsUnchangedWithoutAKeyboard() {
        let container = CGSize(width: 1_376, height: 1_032)
        let policy = TouchWidgetPopupPlacementPolicy(
            containerSize: container,
            keyboardHeight: 0
        )

        #expect(!policy.isClampedByKeyboard)
        #expect(policy.availableRect.width == container.width)
        #expect(
            policy.availableRect.height
                == container.height - TouchWidgetPopupPlacementPolicy.keyboardGap
        )
        #expect(policy.contentMaxSize.height > 430)
    }

    /// A scroll region sized past the panel's remaining space is what clips a
    /// popup's bottom band, so the budget subtracts the fixed furniture and
    /// never returns more than the panel has left.
    @Test func scrollViewportTakesOnlyThePanelSpaceLeftByFixedRows() {
        #expect(
            PopupViewportPolicy.scrollViewportHeight(
                panelHeight: 724,
                reservedHeight: 394
            ) == 330
        )
        #expect(
            PopupViewportPolicy.scrollViewportHeight(
                panelHeight: 369,
                reservedHeight: 214
            ) == 155
        )
        // Never negative, and never below one usable row.
        #expect(
            PopupViewportPolicy.scrollViewportHeight(
                panelHeight: 240,
                reservedHeight: 400
            ) == 44
        )
        #expect(
            PopupViewportPolicy.scrollViewportHeight(
                panelHeight: 240,
                reservedHeight: -20,
                minimum: -10
            ) == 240
        )
    }

    @Test func reducesScrollableContentByThePanelHeightDeficit() {
        #expect(
            PopupViewportPolicy.flexibleContentHeight(
                preferred: 326,
                preferredPanelHeight: 638,
                resolvedPanelHeight: 369,
                minimum: 64
            ) == 64
        )
        #expect(
            PopupViewportPolicy.flexibleContentHeight(
                preferred: 366,
                preferredPanelHeight: 520,
                resolvedPanelHeight: 369,
                minimum: 96
            ) == 215
        )
    }

    private func sourceText(_ relativePath: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }
}
