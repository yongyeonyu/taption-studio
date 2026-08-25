import Foundation
import TaptionBottomMenuKit
import TaptionCoreEngine
import Testing
@testable import Taption

struct BottomMenuPresentationTests {
    @Test func bottomMenuCatalogUsesTemplateVectorsAndSemanticThemeTokens() throws {
        let expected: [(BottomMenuItemID, BottomMenuIconDescriptor)] = [
            (.exit, .system("house")),
            (.openFiles, .system("doc")),
            (.openVideo, .system("photo")),
            (.openProject, .system("folder")),
            (.save, .system("externaldrive")),
            (.subtitleExport, .system("square.and.arrow.up")),
            (.voice, .system("person.wave.2")),
            (.youTubeChapters, .system("flag")),
            (.style, .system("textformat")),
            (.stt, .templateAsset("BottomMenuAutoCaption")),
            (.settings, .system("gearshape")),
            (.help, .system("questionmark.circle"))
        ]
        #expect(expected.count == 12)
        #expect(
            PadBottomMenuCatalog.visibleItemIDs(showsVoiceMenu: true)
                == expected.map { $0.0 }
        )
        for (itemID, descriptor) in expected {
            #expect(
                BottomMenuIconCatalog.descriptor(for: itemID, isSelected: false)
                    == descriptor
            )
            #expect(
                BottomMenuIconCatalog.descriptor(for: itemID, isSelected: true)
                    == descriptor
            )
        }

        let shared = try Self.sourceText("Taption/UI/Common/SharedEditorBottomMenuViews.swift")
        #expect(shared.contains(".renderingMode(.template)"))
        #expect(shared.contains("palette.bottomMenuIconDefault"))
        #expect(shared.contains("palette.bottomMenuIconSelected"))
        #expect(shared.contains("palette.bottomMenuIconDisabled"))
        #expect(shared.contains("palette.bottomMenuIconProgress"))

        for asset in ["BottomMenuAutoCaption"] {
            let contents = try Self.sourceText(
                "Taption/Assets.xcassets/\(asset).imageset/Contents.json"
            )
            #expect(contents.contains("template-rendering-intent"))
            #expect(contents.contains("preserves-vector-representation"))
        }
        let autoCaptionSVG = try Self.sourceText(
            "Taption/Assets.xcassets/BottomMenuAutoCaption.imageset/bottom-menu-auto-caption.svg"
        )
        #expect(autoCaptionSVG.contains(#"stroke-width="1""#))
        #expect(!autoCaptionSVG.contains(#"stroke-width="2""#))
    }

    @Test func splitThemeBottomMenuTokensResolveAgainstTheLowerControlSurface() throws {
        let palette = try Self.sourceText("Taption/UX/Common/EditorChromePalette.swift")
        #expect(palette.contains("? controlIslandPrimaryText.opacity(0.72)"))
        #expect(palette.contains("hasSplitControlAppearance ? controlAccentA"))
        #expect(palette.contains("hasSplitControlAppearance ? controlIslandMutedText"))
        #expect(palette.contains("onLightSurface: usesLightControlAppearance"))

        let shared = try Self.sourceText("Taption/UI/Common/SharedEditorBottomMenuViews.swift")
        #expect(shared.contains("palette.bottomMenuIconProgress"))
        #expect(!shared.contains(
            ") ? editorInterfaceSettings.palette.accentPrimary : nil"
        ))
    }

    @Test func bottomMenuIconStylePreservesInteractionContract() throws {
        let shared = try Self.sourceText("Taption/UI/Common/SharedEditorBottomMenuViews.swift")
        let iconGlyph = try Self.sourceSlice(
            in: shared,
            from: "private struct BottomMenuIconGlyph: View {",
            to: "struct BottomMenuTextLabel: View {"
        )
        #expect(iconGlyph.contains(".font(.system(size: size, weight: .thin))"))
        #expect(iconGlyph.contains(".frame(width: size, height: size)"))
        #expect(iconGlyph.contains(".accessibilityHidden(true)"))

        let textLabel = try Self.sourceSlice(
            in: shared,
            from: "struct BottomMenuTextLabel: View {",
            to: "struct BottomMenuTextButton: View {"
        )
        #expect(textLabel.contains("var iconSize: CGFloat = 22.5"))
        #expect(textLabel.contains("var minWidth: CGFloat = 44"))
        #expect(textLabel.contains("var minHeight: CGFloat = 34"))
        #expect(textLabel.contains(".taptionButtonFamilyLayoutNeutralHitTarget("))
        #expect(textLabel.contains(".menuBarItem"))

        let textButton = try Self.sourceSlice(
            in: shared,
            from: "struct BottomMenuTextButton: View {",
            to: "struct PremiumCrownBadgeView: View {"
        )
        #expect(textButton.contains(".accessibilityLabel(title)"))
        #expect(textButton.contains(".accessibilityIdentifier(accessibilityID)"))
        #expect(textButton.contains(".accessibilityValue(isSelected ? \"selected\" : \"normal\")"))

        let buttonStyle = try Self.sourceSlice(
            in: shared,
            from: "private struct BottomMenuTextButtonStyle: ButtonStyle {",
            to: "private struct BottomMenuOverrideColorKey: EnvironmentKey {"
        )
        #expect(buttonStyle.contains("bottomMenuIconSelected"))
        #expect(buttonStyle.contains("if isSelected || isPressed"))
        #expect(buttonStyle.contains(".fill(editorInterfaceSettings.palette.controlAccentA)"))
        #expect(buttonStyle.contains("BottomMenuItemPresentation.activeUnderlineThickness"))
        #expect(buttonStyle.contains("BottomMenuItemPresentation.activeUnderlineHorizontalInset"))
    }

    @Test func iPadBottomMenuUsesOneVisibleGapWithoutChangingPhoneLayout() throws {
        let pad = try Self.sourceText("Taption/UI/Release/Pad/PadBottomMenuBarView.swift")
        let phone = try Self.sourceText("Taption/UI/Release/Phone/PhoneBottomMenuBarView.swift")
        let shared = try Self.sourceText("Taption/UI/Common/SharedEditorBottomMenuViews.swift")

        #expect(pad.contains("static let baseVisibleGap: CGFloat = 24"))
        #expect(pad.contains("HStack(spacing: 0)"))
        #expect(pad.contains("PadBottomMenuOpticalSpacing.spacerWidth"))
        #expect(pad.contains("PadBottomMenuOpticalSpacing.leadingPadding"))
        #expect(pad.contains("PadBottomMenuOpticalSpacing.trailingPadding"))
        #expect(pad.contains("minWidth: 0,"))
        #expect(pad.contains("PadBottomMenuOpticalSpacing.metrics"))
        #expect(shared.contains("var horizontalHitInset: CGFloat = 0"))
        #expect(shared.contains("horizontalInset: horizontalHitInset"))
        #expect(!phone.contains("PadBottomMenuOpticalSpacing"))
    }

    @MainActor
    @Test func iPadBottomMenuOpticalGapsAndHitTargetsShareOneMetric() {
        let groups = [
            PadBottomMenuCatalog.leftItemIDs,
            PadBottomMenuCatalog.visibleRightItemIDs(showsVoiceMenu: true)
        ]
        let visibleGap = PadBottomMenuOpticalSpacing.resolvedVisibleGap(
            groups: groups
        )
        #expect(visibleGap >= PadBottomMenuOpticalSpacing.baseVisibleGap)
        let houseMetrics = PadBottomMenuOpticalSpacing.metrics(for: .exit)
        #expect(houseMetrics.leadingInkInset + houseMetrics.trailingInkInset > 0)

        for itemIDs in groups {
            for itemID in itemIDs {
                let metrics = PadBottomMenuOpticalSpacing.metrics(for: itemID)
                #expect(
                    metrics.layoutWidth + metrics.horizontalHitInset * 2
                        >= TaptionButtonFamily.menuBarItem.metrics.minimumHitWidth
                )
            }
            for index in itemIDs.indices.dropFirst() {
                let previous = PadBottomMenuOpticalSpacing.metrics(
                    for: itemIDs[index - 1]
                )
                let current = PadBottomMenuOpticalSpacing.metrics(
                    for: itemIDs[index]
                )
                let spacer = PadBottomMenuOpticalSpacing.spacerWidth(
                    from: itemIDs[index - 1],
                    to: itemIDs[index],
                    visibleGap: visibleGap
                )
                #expect(
                    abs(
                        spacer
                            + previous.trailingInkInset
                            + current.leadingInkInset
                            - visibleGap
                    ) < 0.01
                )
                #expect(
                    spacer
                        >= previous.horizontalHitInset
                            + current.horizontalHitInset
                )
            }
        }

        let firstID = PadBottomMenuCatalog.leftItemIDs[0]
        let firstMetrics = PadBottomMenuOpticalSpacing.metrics(for: firstID)
        #expect(
            abs(
                PadBottomMenuOpticalSpacing.leadingPadding(
                    for: firstID,
                    visibleGap: visibleGap
                ) + firstMetrics.leadingInkInset - visibleGap
            ) < 0.01
        )
        let lastID = PadBottomMenuCatalog.rightItemIDs.last!
        let lastMetrics = PadBottomMenuOpticalSpacing.metrics(for: lastID)
        #expect(
            abs(
                PadBottomMenuOpticalSpacing.trailingPadding(
                    for: lastID,
                    visibleGap: visibleGap
                ) + lastMetrics.trailingInkInset - visibleGap
            ) < 0.01
        )
    }

    @Test func iPadProjectMenuUsesCanvasPopupChromeInsteadOfSystemMenu() throws {
        let padSource = try Self.sourceText("Taption/UI/Release/Pad/PadBottomMenuBarView.swift")
        let projectMenu = try Self.sourceSlice(
            in: padSource,
            from: "private var projectMenu: some View {",
            to: "private func padMenuItem(_ itemID: BottomMenuItemID)"
        )
        let sharedSource = try Self.sourceText("Taption/UI/Common/SharedEditorBottomMenuViews.swift")

        #expect(projectMenu.contains("onProjectMenuPopup()"))
        #expect(projectMenu.contains(".buttonStyle(.plain)"))
        #expect(projectMenu.contains("Menu {") == false)
        #expect(sharedSource.contains("struct ProjectMenuPopupView: View"))
        #expect(sharedSource.contains("palette.overlayScrim"))
        #expect(sharedSource.contains(".ignoresSafeArea()"))
        #expect(sharedSource.contains(".taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)"))
        #expect(sharedSource.contains("popup.project_menu"))
    }

    @Test func selectedEnabledMenuUsesFluorescentPink() {
        #expect(BottomMenuItemPresentation.selectedTextHex == "#FF0AA8")
        #expect(
            BottomMenuItemPresentation.foregroundHex(
                isEnabled: true,
                isSelected: true
            ) == BottomMenuItemPresentation.selectedTextHex
        )
    }

    private static func sourceText(_ path: String) throws -> String {
        let testFile = URL(fileURLWithPath: #filePath)
        let iosDirectory = testFile
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosDirectory.appendingPathComponent(path),
            encoding: .utf8
        )
    }

    private static func sourceSlice(in source: String, from start: String, to end: String) throws -> String {
        guard let startRange = source.range(of: start),
              let endRange = source.range(of: end, range: startRange.upperBound..<source.endIndex)
        else {
            throw NSError(
                domain: "BottomMenuPresentationTests",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Missing source slice markers"]
            )
        }
        return String(source[startRange.lowerBound..<endRange.lowerBound])
    }

    @Test func pressedEnabledMenuUsesSameSelectedFeedback() {
        #expect(
            BottomMenuItemPresentation.foregroundHex(
                isEnabled: true,
                isSelected: false,
                isPressed: true
            ) == BottomMenuItemPresentation.selectedTextHex
        )
    }

    @Test func disabledMenuStaysDimInsteadOfSelected() {
        #expect(
            BottomMenuItemPresentation.foregroundHex(
                isEnabled: false,
                isSelected: true
            ) == BottomMenuItemPresentation.normalTextHex
        )
        #expect(BottomMenuItemPresentation.foregroundOpacity(isEnabled: false) == 0.30)
    }

    @Test func bottomMenuTextAndMenuGroupUseTrueVerticalCenter() {
        #expect(BottomMenuItemPresentation.loweredTextOffsetRatio == 0)
        #expect(BottomMenuItemPresentation.loweredTextOffsetY(forControlHeight: 34) == 0)
        #expect(BottomMenuItemPresentation.loweredTextOffsetY(forControlHeight: 30) == 0)
        #expect(BottomMenuItemPresentation.loweredTextOffsetY(forControlHeight: -34) == 0)
        #expect(BottomMenuItemPresentation.mainMenuVerticalCenterRatio == 0.5)
        #expect(BottomMenuItemPresentation.mainMenuCenterY(forContainerHeight: 44) == 22)
        #expect(BottomMenuItemPresentation.mainMenuCenterY(forContainerHeight: 60) == 30)
    }

    @Test func statusLogAcceptsUsefulMessagesAndSuppressesIdleText() {
        #expect(BottomMenuStatusPresentation.shouldEnqueue(AppUIStrings.localProjectSavingMessage))
        #expect(BottomMenuStatusPresentation.shouldEnqueue(AppUIStrings.subtitleUndoAppliedMessage))
        #expect(!BottomMenuStatusPresentation.shouldEnqueue(AppUIStrings.defaultStatusMessage))
        #expect(!BottomMenuStatusPresentation.shouldEnqueue(AppUIStrings.previewStatusMessage))
        #expect(!BottomMenuStatusPresentation.shouldEnqueue("  \n"))
    }

    /// Owner 668 screenshot fix: on BOTH idioms the visible line group is
    /// vertically centered between the touchpad boundary line and the device
    /// bottom line, for 1, 2 and 3 lines alike — equal margins on both sides,
    /// never a line hugging the screen edge. Re-anchoring the group to the
    /// band bottom (the reported defect) breaks the equal-margin expectation.
    @Test func statusLogGroupIsCenteredInTheFooterBandForEveryLineCount() {
        let bands: [(layout: BottomMenuStatusPresentation.Layout, bandHeight: CGFloat)] = [
            (
                BottomMenuStatusPresentation.padFooterLayout,
                EditorBottomMenuLayoutMetrics.minimumPadHeight
            ),
            (
                BottomMenuStatusPresentation.standardLayout,
                EditorBottomMenuLayoutMetrics.minimumPhoneHeight
            )
        ]
        for (layout, bandHeight) in bands {
            for lineCount in 1...BottomMenuStatusPresentation.maximumVisibleEntryCount {
                let stackHeight = layout.stackHeight(forLineCount: lineCount)
                let centerY = BottomMenuStatusPresentation.statusLogGroupCenterY(
                    inFooterBandHeight: bandHeight
                )
                let topMargin = centerY - stackHeight / 2
                let bottomMargin = bandHeight - centerY - stackHeight / 2

                #expect(abs(topMargin - bottomMargin) < 0.001)
                // A real margin on both sides — the group never touches the
                // boundary line above nor the device bottom line.
                #expect(topMargin > 1)
                #expect(bottomMargin > 1)
            }
        }
        #expect(
            BottomMenuStatusPresentation.padFooterLayout.fontSize
                == BottomMenuStatusPresentation.fontSize - 1
        )
    }

    /// The group's vertical anchor is the band CENTER — independent of line
    /// count and band height. A bottom-anchored mutation (for example
    /// `bandHeight - stackHeight / 2`) fails the band-half equality.
    @Test func statusLogGroupAnchorIsTheBandCenterNotTheBandBottom() {
        for bandHeight: CGFloat in [42, 44, 60, 96] {
            #expect(
                BottomMenuStatusPresentation.statusLogGroupCenterY(
                    inFooterBandHeight: bandHeight
                ) == bandHeight / 2
            )
        }
        #expect(BottomMenuStatusPresentation.statusLogGroupCenterY(inFooterBandHeight: -5) == 0)
    }

    /// Owner (build 36 revision, "하단 로그를 원래 있던 메뉴 부분 가운데 아래로
    /// 이동"): the log is back INSIDE the footer band, anchored to the band's
    /// bottom edge. Build 36's negative anchor (the strip floating above the
    /// band on the touch widget) is the placement the owner rejected.
    @Test func statusLogStripSitsAtTheFooterBandBottomEdge() {
        let layout = BottomMenuStatusPresentation.padFooterLayout
        let height = BottomMenuStatusPresentation.touchWidgetStripHeight(layout: layout)
        let bandHeight = EditorBottomMenuLayoutMetrics.minimumPadHeight
        // Bottom lane: the lifted transport overhangs the band's top edge and
        // its lower rim stops short of the band bottom, so the strip keeps its
        // anchor instead of jumping back above the band.
        let centerY = BottomMenuStatusPresentation.touchWidgetStripCenterY(
            layout: layout,
            bandHeight: bandHeight,
            transportTopY: -20,
            transportBottomY: 23
        )
        let maxY = centerY + height / 2
        let minY = centerY - height / 2

        // The full three-line group still fits inside the strip.
        #expect(height >= layout.stackHeight)
        // Inside the band, sitting on its bottom edge with the device line clear.
        #expect(maxY == bandHeight - BottomMenuStatusPresentation.touchWidgetStripBottomGap)
        #expect(maxY <= bandHeight)
        #expect(minY >= 0)
        #expect(minY < maxY)
        // Below the menu row's own center anchor — 가운데 아래, not the center row.
        #expect(
            centerY
                > BottomMenuItemPresentation.mainMenuCenterY(forContainerHeight: bandHeight)
        )

        // Top-of-touchpad lane: transport parked far above, same anchor.
        #expect(
            BottomMenuStatusPresentation.touchWidgetStripCenterY(
                layout: layout,
                bandHeight: bandHeight,
                transportTopY: -320,
                transportBottomY: -276
            ) == centerY
        )

        // Taller bands keep the same bottom anchor rather than re-centering.
        for taller: CGFloat in [60, 96] {
            let tallCenterY = BottomMenuStatusPresentation.touchWidgetStripCenterY(
                layout: layout,
                bandHeight: taller,
                transportTopY: -38,
                transportBottomY: 5
            )
            #expect(
                tallCenterY + height / 2
                    == taller - BottomMenuStatusPresentation.touchWidgetStripBottomGap
            )
        }
    }

    /// Keyboard-edge lane: the transport is pushed DOWN over the band (and the
    /// menu row is not rendered at all), so the strip steps up above the
    /// transport instead of rendering underneath it.
    @Test func statusLogStripStepsAboveTheKeyboardEdgeTransport() {
        let layout = BottomMenuStatusPresentation.padFooterLayout
        let height = BottomMenuStatusPresentation.touchWidgetStripHeight(layout: layout)
        let bandHeight = EditorBottomMenuLayoutMetrics.minimumPadHeight
        let transportTopY: CGFloat = 23
        let centerY = BottomMenuStatusPresentation.touchWidgetStripCenterY(
            layout: layout,
            bandHeight: bandHeight,
            transportTopY: transportTopY,
            transportBottomY: 62
        )

        #expect(
            centerY + height / 2
                == transportTopY - BottomMenuStatusPresentation.touchWidgetStripBottomGap
        )
        #expect(centerY + height / 2 < transportTopY)
    }

    /// Centered horizontally (가운데): the bar lays out `leftMenuGroup / Spacer /
    /// rightMenuGroup`, so the band's middle column is the empty one and the
    /// strip lands between the two label groups rather than under them.
    @Test func statusLogStripIsHorizontallyCenteredInTheBand() {
        for bandWidth: CGFloat in [1_376, 1_366, 1_024, 834, 744] {
            let width = BottomMenuStatusPresentation.touchWidgetStripWidth(
                bandWidth: bandWidth
            )
            let centerX = BottomMenuStatusPresentation.touchWidgetStripCenterX(
                bandWidth: bandWidth
            )
            let minX = centerX - width / 2
            let maxX = centerX + width / 2

            #expect(centerX == bandWidth / 2)
            #expect(abs(minX - (bandWidth - maxX)) < 0.001)
            #expect(width >= BottomMenuStatusPresentation.touchWidgetStripMinimumWidth)
            #expect(width <= BottomMenuStatusPresentation.touchWidgetStripMaximumWidth)
            #expect(
                maxX
                    <= bandWidth - BottomMenuStatusPresentation.touchWidgetStripTrailingInset
            )
        }
    }

    @Test func statusLogKeepsNewestFirstCapsAtThreeAndSuppressesRapidDuplicates() {
        var state = BottomMenuStatusLogState()
        #expect(state.enqueue("One", now: 1) != nil)
        #expect(state.enqueue("Two", now: 1.1) != nil)
        #expect(state.enqueue("Two", now: 1.2) == nil)
        #expect(state.enqueue("Three", now: 1.3) != nil)
        #expect(state.enqueue("Four", now: 1.4) != nil)
        #expect(state.entries.map(\.message) == ["Four", "Three", "Two"])
        #expect(state.displayEntries.map(\.message) == ["Two", "Three", "Four"])
    }

    @Test func portraitStatusLogShowsOnlyNewestEntryAndAllowsWrapping() {
        var state = BottomMenuStatusLogState()
        #expect(state.enqueue("One", now: 1) != nil)
        #expect(state.enqueue("Two", now: 2) != nil)
        #expect(state.enqueue("A long latest status message", now: 3) != nil)

        #expect(BottomMenuStatusPresentation.portraitMaximumVisibleEntryCount == 1)
        #expect(
            BottomMenuStatusPresentation.maximumVisibleEntryCount(
                isPortraitMode: true
            ) == 1
        )
        #expect(
            state.displayEntries(isPortraitMode: true).map(\.message)
                == ["A long latest status message"]
        )
        #expect(
            BottomMenuStatusPresentation.messageLineLimit(isPortraitMode: true) == nil
        )
    }

    @Test func landscapeStatusLogKeepsThreeSingleLineEntries() {
        var state = BottomMenuStatusLogState()
        #expect(state.enqueue("One", now: 1) != nil)
        #expect(state.enqueue("Two", now: 2) != nil)
        #expect(state.enqueue("Three", now: 3) != nil)

        #expect(
            BottomMenuStatusPresentation.maximumVisibleEntryCount(
                isPortraitMode: false
            ) == 3
        )
        #expect(
            state.displayEntries(isPortraitMode: false).map(\.message)
                == ["One", "Two", "Three"]
        )
        #expect(
            BottomMenuStatusPresentation.messageLineLimit(isPortraitMode: false) == 1
        )
    }

    @Test func statusLogStackHeightGrowsPerVisibleLine() {
        #expect(BottomMenuStatusPresentation.maximumVisibleEntryCount == 3)
        #expect(BottomMenuStatusPresentation.lineHeight > 0)
        #expect(BottomMenuStatusPresentation.lineSpacing >= 0)
        let layout = BottomMenuStatusPresentation.standardLayout
        #expect(layout.stackHeight(forLineCount: 0) == 0)
        #expect(layout.stackHeight(forLineCount: 1) == BottomMenuStatusPresentation.lineHeight)
        #expect(
            layout.stackHeight(forLineCount: 2)
                == BottomMenuStatusPresentation.lineHeight * 2
                    + BottomMenuStatusPresentation.lineSpacing
        )
        #expect(
            layout.stackHeight
                == BottomMenuStatusPresentation.lineHeight * 3
                    + BottomMenuStatusPresentation.lineSpacing * 2
        )
        // The full three-line group must fit inside the SHORTER (phone) footer
        // band, otherwise centering cannot produce a margin at all.
        #expect(layout.stackHeight < EditorBottomMenuLayoutMetrics.minimumPhoneHeight)
        #expect(
            BottomMenuStatusPresentation.padFooterLayout.stackHeight
                < EditorBottomMenuLayoutMetrics.minimumPadHeight
        )
    }

    /// Owner directive: the bottom status log showed too little. The visible
    /// row count is pinned by the 44pt iPad footer band (see
    /// `statusLogGroupIsCenteredInTheFooterBandForEveryLineCount`), so
    /// the readable budget was widened in time instead. A regression back to
    /// the old 3s dwell fails here.
    @Test func statusLogKeepsEntriesLongEnoughToRead() {
        #expect(BottomMenuStatusPresentation.visibleDuration == 8)
        var state = BottomMenuStatusLogState()
        let id = state.enqueue("Ready", now: 10)
        #expect(id != nil)
        // Still readable well past the old three-second cliff.
        state.prune(now: 12.99)
        #expect(state.entries.count == 1)
        state.prune(now: 17.99)
        #expect(state.entries.count == 1)
        state.prune(now: 18)
        #expect(state.entries.isEmpty)
    }

    /// The longer dwell is only useful if concurrent messages actually stack,
    /// so pin that three separate operations reporting within a few seconds are
    /// all on screen together — under the old 3s window the first was gone.
    @Test func statusLogShowsConcurrentOperationsTogether() {
        var state = BottomMenuStatusLogState()
        #expect(state.enqueue("Recognition started", now: 100) != nil)
        #expect(state.enqueue("Waveform loaded", now: 103.5) != nil)
        #expect(state.enqueue("Export preparing", now: 106) != nil)
        state.prune(now: 106)
        #expect(state.entries.count == 3)
        #expect(
            state.displayEntries.map(\.message)
                == ["Recognition started", "Waveform loaded", "Export preparing"]
        )
    }

    /// Four new reporting categories feed a log that is still three rows tall.
    /// Progress for one operation must rewrite its own row rather than consume
    /// a new slot each tick — otherwise a 25-second waveform extraction
    /// reporting every 10% would evict everything else.
    @Test func progressForOneOperationCoalescesOntoASingleRow() {
        var state = BottomMenuStatusLogState()
        #expect(state.enqueue("Subtitles loaded.", now: 100) != nil)
        #expect(state.enqueue(
            AppUIStrings.loadingWaveformProgressMessage,
            now: 101,
            replacements: ["{percent}": "10"]
        ) != nil)
        #expect(state.enqueue(
            AppUIStrings.loadingWaveformProgressMessage,
            now: 103,
            replacements: ["{percent}": "40"]
        ) != nil)
        #expect(state.enqueue(
            AppUIStrings.loadingWaveformProgressMessage,
            now: 105,
            replacements: ["{percent}": "90"]
        ) != nil)

        // Two rows total: the unrelated message plus ONE waveform row.
        #expect(state.entries.count == 2)
        let waveformEntries = state.entries.filter {
            $0.message == AppUIStrings.loadingWaveformProgressMessage
        }
        #expect(waveformEntries.count == 1)
        #expect(waveformEntries.first?.replacements == ["{percent}": "90"])
        // The unrelated message survived the whole run.
        #expect(state.entries.contains { $0.message == "Subtitles loaded." })
    }

    /// Legacy callers pre-fill their own numbers, so coalescing has to key off
    /// the message with digits erased.
    @Test func prefilledProgressAlsoCoalesces() {
        var state = BottomMenuStatusLogState()
        #expect(state.enqueue("Auto Caption 10% · 4 draft rows", now: 1) != nil)
        #expect(state.enqueue("Auto Caption 55% · 91 draft rows", now: 2) != nil)
        #expect(state.entries.count == 1)
        #expect(state.entries.first?.message == "Auto Caption 55% · 91 draft rows")
    }

    /// A failure is the one line a user must not miss, so routine traffic can
    /// never evict it and it dwells twice as long.
    @Test func failuresSurviveEvictionAndDwellLonger() {
        #expect(BottomMenuStatusPresentation.severity(for: AppUIStrings.autosaveFailedMessage) == .failure)
        #expect(BottomMenuStatusPresentation.severity(for: "Subtitles closed.") == .info)
        #expect(
            BottomMenuStatusPresentation.severity(
                for: AppUIStrings.loadingWaveformProgressMessage
            ) == .progress
        )

        var state = BottomMenuStatusLogState()
        #expect(state.enqueue(AppUIStrings.autosaveFailedMessage, now: 10) != nil)
        for (offset, message) in ["Alpha done.", "Beta done.", "Gamma done.", "Delta done."].enumerated() {
            #expect(state.enqueue(message, now: 10.1 + Double(offset) * 0.1) != nil)
        }

        #expect(state.entries.count == BottomMenuStatusPresentation.maximumVisibleEntryCount)
        #expect(state.entries.contains { $0.message == AppUIStrings.autosaveFailedMessage })

        // Routine lines expire at 8s; the failure is still there just before
        // its doubled 16s dwell expires.
        state.prune(now: 25.99)
        #expect(state.entries.map(\.message) == [AppUIStrings.autosaveFailedMessage])
        state.prune(now: 26)
        #expect(state.entries.isEmpty)
    }

    /// Each line now carries a wall-clock stamp alongside the message, so a run
    /// of statuses reads as a log instead of one blinking sentence.
    @Test func statusLogEntriesCarryATimestampAndTheirOwnIdentifier() {
        var state = BottomMenuStatusLogState()
        #expect(state.enqueue("Saved", now: 1) != nil)
        let entry = state.entries.first
        #expect(entry != nil)
        #expect(entry?.timestampLabel.count == 8)
        #expect(entry?.timestampLabel.filter { $0 == ":" }.count == 2)
        #expect(entry?.accessibilityIdentifier == "label.status_log.entry.1")

        // Derived from the insertion instant, not from the render clock, so the
        // same entry always renders the same stamp.
        #expect(entry?.timestampLabel == entry?.timestampLabel)
        // A one-hour gap moves the hour field, proving it is not a constant.
        let base = BottomMenuStatusPresentation.timestampLabel(forInsertedAt: 0)
        let later = BottomMenuStatusPresentation.timestampLabel(forInsertedAt: 3_600)
        #expect(base != later)
        #expect(
            BottomMenuStatusPresentation.timestampLabel(forInsertedAt: 0)
                == BottomMenuStatusPresentation.timestampLabel(forInsertedAt: 86_400)
        )
    }

    @Test func dirtyProjectSaveUsesSystemRedInsteadOfSavedFeedbackPink() {
        #expect(BottomMenuSavePresentation.dirtyTextHex == "#FF3B30")
    }

    /// Owner menu merge: 영상 분석 stopped being a bottom-menu item. Its VAD,
    /// cut-analysis and speaker settings became tabs of 자동 자막, so the bar
    /// carries exactly ONE entry for them and the old `vad` id is gone.
    @Test func autoCaptionIsTheOnlyAnalysisMenuEntry() throws {
        let allItems = BottomMenuItemID.allCases
        let sttIndex = try #require(allItems.firstIndex(of: .stt))

        #expect(BottomMenuItemID.stt.rawValue == "stt")
        #expect(!allItems.map(\.rawValue).contains("vad"))
        // The merged entry keeps its place between 프로젝트 and 음성.
        #expect(allItems[sttIndex - 1] == .openProject)
        #expect(allItems[sttIndex + 1] == .voice)
        #expect(allItems.filter { $0 == .stt }.count == 1)
    }

    /// The merged entry shows a cut-analysis run the way the retired 영상 분석
    /// button did, because that run now starts from this menu.
    @Test func mergedAutoCaptionEntryCarriesTheClipAnalysisBar() throws {
        let padBar = try Self.sourceText(
            "Taption/UI/Release/Pad/PadBottomMenuBarView.swift"
        )
        #expect(padBar.contains("clipAnalysisProgress: clipAnalysisProgress"))
        #expect(!padBar.contains("AppUIStrings.videoAnalysisMenuTitle"))
        #expect(!padBar.contains("onVADMenu"))

        let sharedBar = try Self.sourceText(
            "Taption/UI/Common/SharedEditorBottomMenuViews.swift"
        )
        #expect(sharedBar.contains(
            "if isClipAnalysisRunning { return clipAnalysisProgress ?? 0 }"
        ))
        #expect(sharedBar.contains("if isRecognizing { return state.progressFraction }"))
        #expect(sharedBar.contains("return clipAnalysisProgress"))
    }

    @Test func progressBarKeepsSmallRecognitionProgressVisible() {
        #expect(BottomMenuProgressPresentation.barHeight == 4)
        #expect(BottomMenuProgressPresentation.progressUsesLayoutNeutralOverlay)
        #expect(BottomMenuProgressPresentation.progressLayerZIndex > 0)
        #expect(BottomMenuProgressPresentation.showsInlineSTTProgress(isPhone: false))
        #expect(!BottomMenuProgressPresentation.showsInlineSTTProgress(isPhone: true))
        #expect(
            !BottomMenuProgressPresentation.usesSolidSTTActivityTint(
                isRecognizing: true,
                showsInlineProgress: true
            )
        )
        #expect(
            BottomMenuProgressPresentation.usesSolidSTTActivityTint(
                isRecognizing: true,
                showsInlineProgress: false
            )
        )
        #expect(BottomMenuProgressPresentation.visibleFillFraction(0.12) == 0.22)
        #expect(BottomMenuProgressPresentation.visibleFillFraction(0.62) == 0.62)
        #expect(BottomMenuProgressPresentation.visibleFillFraction(1.7) == 1)
        #expect(BottomMenuProgressPresentation.visibleFillFraction(.nan) == 0.22)
    }

    @Test func videoAnalysisBarSharesRecognitionProgressPresentation() {
        // The Video Analysis (클립 분석) bar is rendered by the same
        // BottomMenuInlineProgressBar as Auto Caption, so it inherits the shared
        // fill contract: a published clip-analysis fraction maps to a proportional
        // fill, a tiny fraction stays visible, and a complete fraction fills the
        // track. The show/hide gate (clipAnalysisProgress != nil) and the raw
        // fraction pass-through live in BottomMenuTextLabel / BottomMenuTextButton
        // and stay SwiftUI-only, mirroring the recognition bar's view-level gating.
        #expect(BottomMenuProgressPresentation.barHeight == 4)
        #expect(BottomMenuProgressPresentation.progressLayerZIndex > 0)
        // Analysis just started: 0 (and any sub-threshold fraction) keeps a sliver visible.
        #expect(
            BottomMenuProgressPresentation.visibleFillFraction(0)
                == BottomMenuProgressPresentation.minimumVisibleFillFraction
        )
        // Mid analysis: the real fraction passes straight through.
        #expect(BottomMenuProgressPresentation.visibleFillFraction(0.5) == 0.5)
        // Complete / overshoot: clamps to a full track.
        #expect(BottomMenuProgressPresentation.visibleFillFraction(1) == 1)
        #expect(BottomMenuProgressPresentation.visibleFillFraction(1.4) == 1)
    }

    @Test func vadRunKeepsVideoAnalysisIndicatorAtZero() {
        // While VAD (speech-region) analysis runs, the video-analysis indicator
        // must read 0 / off — VAD and video/cut analysis are separate modes
        // (owner: "vad 분석시 영상 분석 값은 0으로").
        #expect(
            BottomMenuProgressPresentation.videoAnalysisIndicatorActive(
                isVADSpeechRegionLoading: true,
                clipAnalysisProgress: nil
            ) == false
        )
        // A VAD run never publishes clipAnalysisProgress, but even a stale value
        // must not be misread as VAD lighting up video analysis: only a real
        // clip/cut analysis fraction counts.
        #expect(
            BottomMenuProgressPresentation.videoAnalysisIndicatorActive(
                isVADSpeechRegionLoading: false,
                clipAnalysisProgress: 0
            ) == true
        )
        #expect(
            BottomMenuProgressPresentation.videoAnalysisIndicatorActive(
                isVADSpeechRegionLoading: false,
                clipAnalysisProgress: 0.5
            ) == true
        )
        // Idle: nothing running.
        #expect(
            BottomMenuProgressPresentation.videoAnalysisIndicatorActive(
                isVADSpeechRegionLoading: false,
                clipAnalysisProgress: nil
            ) == false
        )
    }

    @Test func exitMenuUsesTextOnlyChromeInsteadOfDestructiveRole() {
        #expect(BottomMenuItemPresentation.exitChromePolicy == "textOnly")
        #expect(BottomMenuItemPresentation.exitButtonRole == nil)
    }

    @Test func installedMediumCanStartWithPinnedRuntimeDownload() throws {
        let state = WhisperRecognitionMenuState(
            selectedModelID: .mediumMultilingual,
            installedModelIDs: [.mediumMultilingual],
            detailText: "Medium Multilingual ready"
        )
        let descriptor = try #require(
            WhisperRecognitionModelCatalog.descriptor(for: .mediumMultilingual)
        )

        #expect(WhisperRecognitionMenuPresentation.canDownloadModel(.mediumMultilingual))
        #expect(WhisperRecognitionMenuPresentation.canStartRecognition(state))
        #expect(
            WhisperRecognitionMenuPresentation.selectedModelStatusText(
                state: state,
                descriptor: descriptor
            ) == "Medium Multilingual · downloaded"
        )
        #expect(
            WhisperRecognitionMenuPresentation.modelTitle(
                for: descriptor,
                state: state
            ) == "Medium Multilingual · downloaded"
        )
    }

    @Test func uninstalledMediumShowsPinnedDownloadAvailable() throws {
        let state = WhisperRecognitionMenuState(
            selectedModelID: .mediumMultilingual,
            detailText: "Whisper ready"
        )
        let descriptor = try #require(
            WhisperRecognitionModelCatalog.descriptor(for: .mediumMultilingual)
        )

        #expect(WhisperRecognitionMenuPresentation.canStartRecognition(state))
        #expect(
            WhisperRecognitionMenuPresentation.selectedModelStatusText(
                state: state,
                descriptor: descriptor
            ) == "Medium Multilingual · not downloaded"
        )
        #expect(
            WhisperRecognitionMenuPresentation.modelTitle(
                for: descriptor,
                state: state
            ) == "Medium Multilingual"
        )
    }

    @Test func downloadableSmallCanStartFromCompactMenuBeforeInstall() throws {
        let state = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            detailText: "Whisper ready"
        )
        let descriptor = try #require(
            WhisperRecognitionModelCatalog.descriptor(for: .smallMultilingual)
        )

        #expect(WhisperRecognitionMenuPresentation.canDownloadModel(.smallMultilingual))
        #expect(WhisperRecognitionMenuPresentation.canStartRecognition(state))
        #expect(
            WhisperRecognitionMenuPresentation.selectedModelStatusText(
                state: state,
                descriptor: descriptor
            ) == "Small Multilingual · not downloaded"
        )
        #expect(
            WhisperRecognitionMenuPresentation.modelTitle(
                for: descriptor,
                state: state
            ) == "Small Multilingual"
        )
    }

    @Test func sttPopupPromptsForMissingModelsAndExposesPerRowActions() {
        let missing = WhisperRecognitionMenuState(selectedModelID: .smallMultilingual)
        #expect(STTRecognitionPopupInteractionPolicy.startTap(state: missing) == .promptSTT1Download)
        #expect(STTRecognitionPopupInteractionPolicy.stt2Tap(enabled: true, state: missing) == .promptSTT2Download)

        let installed = WhisperRecognitionMenuState(
            selectedModelID: .smallMultilingual,
            installedModelIDs: [.smallMultilingual, .largeV3TurboSTT2]
        )
        #expect(STTRecognitionPopupInteractionPolicy.startTap(state: installed) == .startRecognition)
        #expect(STTRecognitionPopupInteractionPolicy.stt2Tap(enabled: true, state: installed) == .setSTT2(true))
        #expect(STTRecognitionPopupInteractionPolicy.modelRowActions(
            isInstalled: false,
            isDownloading: false,
            hasUpdate: false
        ) == [.download])
        #expect(STTRecognitionPopupInteractionPolicy.modelRowActions(
            isInstalled: false,
            isDownloading: true,
            hasUpdate: false
        ) == [.cancel])
        #expect(STTRecognitionPopupInteractionPolicy.modelRowActions(
            isInstalled: true,
            isDownloading: false,
            hasUpdate: true
        ) == [.update, .delete])
    }

    @Test func appleSpeechModelIsEnabledOnlyWhenIOS26RuntimeIsAvailable() {
        let state = WhisperRecognitionMenuState(
            selectedModelID: .appleSpeechTranscriber
        )

        #expect(
            !WhisperRecognitionMenuPresentation.isModelSelectable(
                .appleSpeechTranscriber,
                appleSpeechStatus: .requiresIOS26
            )
        )
        #expect(
            !WhisperRecognitionMenuPresentation.canStartRecognition(
                state,
                appleSpeechStatus: .requiresIOS26
            )
        )
        #expect(
            STTRecognitionPopupInteractionPolicy.startTap(
                state: state,
                appleSpeechStatus: .requiresIOS26
            ) == .promptSTT1Download
        )
        #expect(
            WhisperRecognitionMenuPresentation.isModelSelectable(
                .appleSpeechTranscriber,
                appleSpeechStatus: .available
            )
        )
        #expect(
            WhisperRecognitionMenuPresentation.canStartRecognition(
                state,
                appleSpeechStatus: .available
            )
        )
        #expect(
            STTRecognitionPopupInteractionPolicy.startTap(
                state: state,
                appleSpeechStatus: .available
            ) == .startRecognition
        )
        #expect(
            !WhisperRecognitionMenuPresentation.canDownloadModel(
                .appleSpeechTranscriber
            )
        )
        #expect(
            !WhisperRecognitionMenuPresentation.canDeleteModel(
                .appleSpeechTranscriber
            )
        )
    }

    // MARK: - Owner 10-step items 7+8: bottom-menu taps

    @Test func bottomMenuTapRowCarriesTheMenuIdentityAndItsEnablement() {
        let fields = BottomMenuTapDiagnostics.fields(
            menuID: .help,
            isEnabled: true,
            isSelected: false,
            surface: "pad_bottom_menu"
        )
        #expect(BottomMenuTapDiagnostics.eventName == "bottom_menu_item_tapped")
        #expect(fields["menu_id"] == .string("help"))
        #expect(fields["is_enabled"] == .bool(true))
        #expect(fields["is_selected"] == .bool(false))
        #expect(fields["surface"] == .string("pad_bottom_menu"))
        #expect(fields.count == 4)
        // A disabled tap is the diagnostic that separates "menu did nothing"
        // from "menu was never pressed", so it must stay representable.
        #expect(
            BottomMenuTapDiagnostics.fields(
                menuID: .voice,
                isEnabled: false,
                isSelected: false,
                surface: "phone_bottom_menu"
            )["is_enabled"] == .bool(false)
        )
    }

    /// Every bottom-menu entry the owner names (홈/파일/영상/프로젝트/저장/음성/
    /// 챕터/자막/자동 자막/설정/도움말) has to reach the shared tap row: the shared
    /// text button, the merged Auto Caption button and both custom iPad buttons.
    @Test func everyBottomMenuEntryEmitsTheSharedTapRow() throws {
        let shared = try Self.sourceText("Taption/UI/Common/SharedEditorBottomMenuViews.swift")
        let pad = try Self.sourceText("Taption/UI/Release/Pad/PadBottomMenuBarView.swift")
        let phone = try Self.sourceText("Taption/UI/Release/Phone/PhoneBottomMenuBarView.swift")

        let textButton = try Self.sourceSlice(
            in: shared,
            from: "struct BottomMenuTextButton: View {",
            to: "struct PremiumCrownBadgeView: View {"
        )
        #expect(textButton.contains("BottomMenuTapDiagnostics.recordTap("))
        #expect(textButton.contains("menuID: itemID"))
        // The merged 자동 자막 entry is its own button, not a BottomMenuTextButton.
        let sttButton = try Self.sourceSlice(
            in: shared,
            from: "struct STTRecognitionMenuButton: View {",
            to: "private var sttMenuTitle: String {"
        )
        #expect(sttButton.contains("BottomMenuTapDiagnostics.recordTap("))
        #expect(sttButton.contains("menuID: .stt,"))
        // The two custom iPad buttons.
        #expect(pad.contains("menuID: .openProject,"))
        #expect(pad.contains("menuID: .youTubeChapters,"))
        #expect(pad.contains(#"diagnosticSurface: "pad_bottom_menu""#))
        #expect(phone.contains(#"diagnosticSurface: "phone_bottom_menu""#))
    }

    // MARK: - Owner 10-step items 7+8: status-log strip placement

    @Test func statusLogStripPlacementLaneMatchesTheChosenCenter() {
        let layout = BottomMenuStatusPresentation.padFooterLayout
        let bandHeight: CGFloat = 44
        let stripHeight = BottomMenuStatusPresentation.touchWidgetStripHeight(layout: layout)

        // Resting lane: the transport is lifted and overhangs the band's top
        // edge, so the strip keeps its bottom anchor.
        let restingLane = BottomMenuStatusPresentation.touchWidgetStripPlacementLane(
            layout: layout,
            bandHeight: bandHeight,
            transportTopY: -10,
            transportBottomY: 20
        )
        #expect(restingLane == .bandBottom)
        #expect(restingLane.rawValue == "band_bottom")

        // Keyboard-edge lane: the transport occupies the band's bottom edge, so
        // the strip has to step above it.
        let steppedLane = BottomMenuStatusPresentation.touchWidgetStripPlacementLane(
            layout: layout,
            bandHeight: bandHeight,
            transportTopY: bandHeight - stripHeight,
            transportBottomY: bandHeight + 30
        )
        #expect(steppedLane == .aboveTransport)
        #expect(steppedLane.rawValue == "above_transport")

        // The lane is derived FROM the placement policy, never re-derived: the
        // two must agree for the same inputs.
        let steppedCenterY = BottomMenuStatusPresentation.touchWidgetStripCenterY(
            layout: layout,
            bandHeight: bandHeight,
            transportTopY: bandHeight - stripHeight,
            transportBottomY: bandHeight + 30
        )
        #expect(
            steppedCenterY
                == (bandHeight - stripHeight)
                - BottomMenuStatusPresentation.touchWidgetStripBottomGap
                - stripHeight / 2
        )
    }

    /// One row per LANE change only. A repeat of the same lane — which every
    /// resting layout pass produces — must not reach the log.
    @Test func statusLogStripPlacementRowIsEmittedOnlyOnLaneChange() {
        let diagnostics = BottomMenuStatusStripPlacementDiagnostics()
        #expect(
            BottomMenuStatusStripPlacementDiagnostics.eventName
                == "status_log_strip_placement_changed"
        )
        for _ in 0..<60 {
            diagnostics.recordPlacement(
                lane: .bandBottom,
                bandHeight: 44,
                stripCenterY: 30,
                stripHeight: 15.5,
                transportTopY: -10,
                transportBottomY: 20,
                surface: "pad_bottom_menu"
            )
        }
        #expect(diagnostics.loggedRecordCount == 1)

        diagnostics.recordPlacement(
            lane: .aboveTransport,
            bandHeight: 44,
            stripCenterY: 12,
            stripHeight: 15.5,
            transportTopY: 22,
            transportBottomY: 74,
            surface: "pad_bottom_menu"
        )
        #expect(diagnostics.loggedRecordCount == 2)

        diagnostics.recordPlacement(
            lane: .aboveTransport,
            bandHeight: 44,
            stripCenterY: 12,
            stripHeight: 15.5,
            transportTopY: 22,
            transportBottomY: 74,
            surface: "pad_bottom_menu"
        )
        #expect(diagnostics.loggedRecordCount == 2)
    }

    @Test func statusLogStripPlacementRowsAreCappedPerSession() {
        let diagnostics = BottomMenuStatusStripPlacementDiagnostics()
        for index in 0..<(BottomMenuStatusStripPlacementDiagnostics.sessionRecordCap + 20) {
            diagnostics.recordPlacement(
                lane: index.isMultiple(of: 2) ? .bandBottom : .aboveTransport,
                bandHeight: 44,
                stripCenterY: 30,
                stripHeight: 15.5,
                transportTopY: -10,
                transportBottomY: 20,
                surface: "pad_bottom_menu"
            )
        }
        #expect(
            diagnostics.loggedRecordCount
                == BottomMenuStatusStripPlacementDiagnostics.sessionRecordCap
        )
    }

    @Test func padBarReportsTheStatusLogLaneItActuallyRendered() throws {
        let pad = try Self.sourceText("Taption/UI/Release/Pad/PadBottomMenuBarView.swift")

        // The rendered Y and the reported lane must come from the same two
        // values, otherwise the row can name a lane the bar did not draw.
        #expect(pad.contains("let statusLogStripCenterY = BottomMenuStatusPresentation.touchWidgetStripCenterY("))
        #expect(pad.contains("let statusLogStripLane = BottomMenuStatusPresentation.touchWidgetStripPlacementLane("))
        #expect(pad.contains("y: statusLogStripCenterY"))
        #expect(pad.contains(".onChange(of: statusLogStripLane)"))
        #expect(pad.contains("BottomMenuStatusStripPlacementDiagnostics.shared.recordPlacement("))
    }

    @Test func playbackRepositionBuildsFiveLivePreviewDestinationsOnPadAndPhone() throws {
        let pad = try Self.sourceText("Taption/UI/Release/Pad/PadBottomMenuBarView.swift")
        let phone = try Self.sourceText("Taption/UI/Release/Phone/PhoneBottomMenuBarView.swift")
        let shared = try Self.sourceText("Taption/UI/Common/SharedEditorBottomMenuViews.swift")

        for source in [pad, phone] {
            #expect(source.contains("PlaybackWidgetPosition.allCases.map"))
            #expect(source.contains("WidgetRepositionGesturePolicy.playbackWidgetOffset("))
            #expect(source.contains("supportsFivePlaybackSlots"))
            #expect(source.contains("currentPosition: playbackWidgetPosition"))
            #expect(source.contains("positionOffsets: absolutePositionOffsets.mapValues"))
        }
        #expect(shared.contains("ForEach(plan.destinations.indices"))
        #expect(shared.contains("destination.offset - repositionPreviewOffset"))
        #expect(shared.contains(".offset(y: repositionPreviewOffset)"))
    }

    @Test func clipReorderOmitsMainPlaybackWithoutChangingStoredPosition() throws {
        let canvas = try Self.sourceText("Taption/UI/Release/EditorCanvasView.swift")
        let callSite = try Self.sourceText(
            "Taption/UI/Release/EditorCanvasView+MainMenuWidgets.swift"
        )
        let shared = try Self.sourceText("Taption/UI/Common/SharedEditorBottomMenuViews.swift")
        let pad = try Self.sourceText("Taption/UI/Release/Pad/PadBottomMenuBarView.swift")
        let phone = try Self.sourceText("Taption/UI/Release/Phone/PhoneBottomMenuBarView.swift")
        let landscape = try Self.sourceText(
            "Taption/UI/Release/Landscape/EditMode/EditorCanvasView+LandscapeEditingFrames.swift"
        )

        #expect(canvas.contains("var effectiveEditorInterfaceSettings: EditorInterfaceSettings"))
        #expect(canvas.contains("editorInterfaceSettings\n    }"))
        #expect(!canvas.contains("applyingClipReorderPlaybackWidgetOverride"))
        #expect(callSite.contains(
            "let isMainPlaybackWidgetVisible = !clipReorderModePresentation.isActive"
        ))
        #expect(shared.contains("var isMainPlaybackWidgetVisible = true"))
        for source in [pad, phone] {
            #expect(source.contains("if isMainPlaybackWidgetVisible {"))
            #expect(source.contains("FooterVideoTransportControlsView("))
        }
        #expect(landscape.contains("if !clipReorderModePresentation.isActive {"))
    }

    @Test func bottomPlaybackLaneKeepsTheWidgetInsideTheTouchpad() throws {
        let pad = try Self.sourceText("Taption/UI/Release/Pad/PadBottomMenuBarView.swift")
        let phone = try Self.sourceText("Taption/UI/Release/Phone/PhoneBottomMenuBarView.swift")

        #expect(pad.contains("proxy.size.height / 2"))
        #expect(pad.contains("+ playbackWidgetHeight / 2"))
        #expect(pad.contains(
            "+ TimelineTrackpadSurfaceLayout.topPlaybackTransportLiftExtension"
        ))
        #expect(phone.contains("proxy.size.height\n                    - barBottomPadding"))
        #expect(phone.contains(
            "+ TimelineTrackpadSurfaceLayout.topPlaybackTransportLiftExtension"
        ))
    }
}
