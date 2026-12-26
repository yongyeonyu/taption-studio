import Foundation
import FinalierProjectFormatKit
import TaptionBottomMenuKit
import Testing
@testable import Taption

/// Owner 07-29: "음성 오른쪽에 챕터 메뉴 추가. 원래 있던 기능인데 어디갔니"
///
/// The chapter menu had not been removed — it was gated on
/// `canExportYouTubeChapters`, so it only appeared once a chapter already
/// existed. The menu was also the only place the feature was explained, which
/// made discovery circular. These tests pin the two halves of the fix:
/// the entry point is unconditional, and the empty state has a way forward.
struct ChapterMenuDiscoverabilityTests {

    // MARK: - "show the menu" vs "there is something to export"

    @Test func menuVisibilityIsNotTheExportPredicate() {
        // The whole bug in one assertion: visibility must not consult markers.
        #expect(ChapterMenuVisibilityContract.showsChapterMenu == true)

        #expect(ChapterMenuVisibilityContract.hasExportableChapters([]) == false)
        #expect(
            ChapterMenuVisibilityContract.hasExportableChapters([
                TimelineMarker(id: "memo-only", frame: 30, label: "private note")
            ]) == false
        )
        #expect(
            ChapterMenuVisibilityContract.hasExportableChapters([
                TimelineMarker(id: "chapter", frame: 30, chapterTitle: "Intro")
            ]) == true
        )
    }

    @Test func defaultChapterTitleNumbersAfterExistingChapters() {
        #expect(
            ChapterMenuVisibilityContract.nextDefaultChapterTitle(prefix: "챕터", existing: [])
                == "챕터 1"
        )
        // Plain memo markers are not chapters and must not consume a number.
        let mixed = [
            TimelineMarker(id: "a", frame: 0, chapterTitle: "Intro"),
            TimelineMarker(id: "b", frame: 60, label: "note"),
            TimelineMarker(id: "c", frame: 120, chapterTitle: "Body")
        ]
        #expect(
            ChapterMenuVisibilityContract.nextDefaultChapterTitle(prefix: "Chapter", existing: mixed)
                == "Chapter 3"
        )
        // Blank prefix falls back rather than producing a leading-space title.
        #expect(
            ChapterMenuVisibilityContract.nextDefaultChapterTitle(prefix: "   ", existing: [])
                == "\(TaptionChapterTextCodec.defaultTitlePrefix) 1"
        )
    }

    // MARK: - the bottom menus mount it unconditionally

    @Test func noBottomMenuGatesTheChapterEntry() throws {
        // The gate flag is gone from every surface it was threaded through, so
        // it cannot be reintroduced by re-wiring a call site.
        for path in [
            "Taption/ContentView.swift",
            "Taption/UI/Common/SharedEditorBottomMenuViews.swift",
            "Taption/UI/Common/SharedEditorBottomMenuSTTViews.swift",
            "Taption/UI/Common/SharedEditorBottomMenuTransportViews.swift",
            "Taption/UI/Release/EditorCanvasView.swift",
            "Taption/UI/Release/EditorCanvasView+MainMenuWidgets.swift",
            "Taption/UI/Release/Pad/PadBottomMenuBarView.swift",
            "Taption/UI/Release/Phone/PhoneBottomMenuBarView.swift"
        ] {
            #expect(try !sourceText(path).contains("showsYouTubeChaptersMenu"), "\(path) still gates chapters")
        }
    }

    @Test func padFooterPlacesChaptersImmediatelyRightOfVoice() throws {
        let source = try sourceText("Taption/UI/Release/Pad/PadBottomMenuBarView.swift")

        let rightItems = PadBottomMenuCatalog.rightItemIDs
        let voice = try #require(rightItems.firstIndex(of: .voice))
        let chapters = try #require(rightItems.firstIndex(of: .youTubeChapters))
        let style = try #require(rightItems.firstIndex(of: .style))
        #expect(chapters == voice + 1)
        #expect(chapters < style)
        #expect(PadBottomMenuCatalog.visibleRightItemIDs(
            showsVoiceMenu: false
        ).contains(.youTubeChapters))
        #expect(source.contains("PadBottomMenuCatalog.visibleRightItemIDs"))

        // One tap opens the list; the copy row that used to sit beside it is
        // gone (owner 07-30: "챕터에 유튜브용 복사 메뉴는 삭제. 중복").
        let chaptersControl = try sourceSlice(
            in: source,
            from: "private var youTubeChaptersMenu: some View {",
            to: "private var projectMenu: some View {"
        )
        #expect(chaptersControl.contains("onShowChapterList()"))
        #expect(!chaptersControl.contains("button.chapters.copy"))
        #expect(!chaptersControl.contains("chapterCopyMenuTitle"))
    }

    // MARK: - exactly one YouTube copy-out, and it lives in the chapter list

    @Test func theOnlyYouTubeCopyOutIsTheChapterListButton() throws {
        // The bottom-menu copy row and the popup it opened are both gone, so
        // the chapter list's button is the single remaining path.
        let panel = try sourceText("Taption/UI/Release/ChapterNavigationListPanelView.swift")
        #expect(panel.contains("button.chapters.copy"))
        #expect(panel.contains("onCopyChapters"))
        #expect(panel.contains("AppUIStrings.chapterExportCopyTitle"))

        let contentView = try sourceText("Taption/ContentView.swift")
        #expect(contentView.contains("model.copyChapterNavigationListToClipboard("))
        // The popup path is fully unwired.
        #expect(!contentView.contains("chapterExportSharePresentation"))
        #expect(!contentView.contains("pendingChapterExportShare"))
        #expect(!contentView.contains("onExportYouTubeChapters"))

        // The format itself was reused, never re-implemented: the clipboard
        // text still comes from YouTubeChapterExport via the view model.
        let viewModel = try sourceText("Taption/UI/Release/ContentViewModel+ChapterExport.swift")
        let copyBody = try sourceSlice(
            in: viewModel,
            from: "func copyYouTubeChaptersToClipboard(",
            to: "        return true"
        )
        #expect(copyBody.contains("youTubeChaptersExportText(titlePrefix: titlePrefix)"))
        #expect(copyBody.contains("UIPasteboard.general.string = text"))
        #expect(copyBody.contains("statusMessage = AppUIStrings.chapterCopiedForYouTubeMessage"))
        #expect(!copyBody.contains("\"0:00\""), "the 0:00 format must not be re-implemented here")
    }

    @Test func chapterFallbackTitlesAndCopyUseTheSelectedInterfaceLanguage() throws {
        let contentView = try sourceText("Taption/ContentView.swift")
        #expect(contentView.contains(
            "titlePrefix: appUILocalization.text(AppUIStrings.chapterDefaultTitlePrefix)"
        ))
        #expect(contentView.contains("model.chapterNavigationEntries("))
        #expect(contentView.contains("model.copyChapterNavigationListToClipboard("))

        // Chapter presentation is now rendered directly by the same editor
        // popup overlay that owns Settings, with no retained-root modifier.
        #expect(contentView.contains(
            "isChapterNavigationListPresented: model.isChapterNavigationListPresented"
        ))
        #expect(!contentView.contains(".chapterNavigationListPresentation("))
        let popupHost = try sourceText(
            "Taption/UI/Release/EditorCanvasView+Popups.swift"
        )
        #expect(popupHost.contains("if isChapterNavigationListPresented"))
        #expect(popupHost.contains("ChapterNavigationListPanelView("))
        let localizedStack = try sourceSlice(
            in: contentView,
            from: "private var localizedMainNavigationStack: some View {",
            to: "private var decoratedMainNavigationStack: some View {"
        )
        #expect(localizedStack.contains(
            ".environment(\\.appUILocalization, appUILocalization)"
        ))
    }

    @Test func copyIsDisabledRatherThanHiddenWhileEmpty() throws {
        // "막다른 길 금지": an empty list still shows the copy button (so the
        // reader learns what the panel is for) but cannot fire it. Add remains
        // available in the shared footer at the bottom-left.
        let panel = try sourceText("Taption/UI/Release/ChapterNavigationListPanelView.swift")
        let footer = try sourceSlice(
            in: panel,
            from: "HStack(spacing: 8) {", // UXD015H P26: footer gap 10 -> 8 (grid)
            to: "private func chapterFooterButton("
        )
        #expect(footer.contains("isEnabled: hasExportableChapters"))
        let helper = try sourceSlice(
            in: panel,
            from: "private func chapterFooterButton(",
            to: "@ViewBuilder"
        )
        #expect(helper.contains(".disabled(!isEnabled)"))
        #expect(!helper.contains(".frame(minWidth: 82)"))
        #expect(!helper.contains("palette.subtleControlFill"))
        #expect(footer.contains("isProminent: true"))
        #expect(!footer.contains("entries.isEmpty ?"))
        #expect(!footer.contains("Color(red:"))
        #expect(!footer.contains("#colorLiteral"))
    }

    @Test func chapterActionsStayInTheSharedBottomFooterForEveryState() throws {
        let panel = try sourceText("Taption/UI/Release/ChapterNavigationListPanelView.swift")
        let emptyBranch = try sourceSlice(
            in: panel,
            from: "if entries.isEmpty {",
            to: "} else {"
        )
        let footer = try sourceSlice(
            in: panel,
            from: "HStack(spacing: 8) {", // UXD015H P26: footer gap 10 -> 8 (grid)
            to: "private func chapterFooterButton("
        )

        #expect(emptyBranch.contains("AppUIStrings.chapterListEmptyMessage"))
        #expect(emptyBranch.contains("label.chapters.empty"))
        #expect(!emptyBranch.contains("button.chapters.add_at_playhead"))
        #expect(footer.contains("button.chapters.add_at_playhead"))
        #expect(footer.contains("button.chapters.copy"))
        #expect(!footer.contains("button.chapters.list_close"))
        #expect(panel.contains("PrimaryEditorPopupScrim("))
        #expect(panel.contains("onDismiss: onClose"))
        #expect(!footer.contains("if !entries.isEmpty"))
    }

    @MainActor
    @Test func chapterCopyButtonHasReadableAndDistinctEnabledStates() {
        for theme in EditorAccentTheme.allCases {
            let palette = EditorChromePalette(isWhiteModeEnabled: theme.prefersLightAppearance, accentTheme: theme)
            let enabled = palette.chapterCopyColors(isEnabled: true)
            let disabled = palette.chapterCopyColors(isEnabled: false)
            #expect(ContrastMath.ratio(of: enabled.ink, on: enabled.fill) >= 4.5, "\(theme)")
            #expect(ContrastMath.ratio(of: disabled.ink, on: disabled.fill) >= 4.5, "\(theme)")
            #expect(ContrastMath.hexString(enabled.fill) != ContrastMath.hexString(disabled.fill), "\(theme)")
        }
    }

    @Test func primaryEditorPopupsShareSizeAndLeaveTheBottomMenuInteractive() throws {
        for path in [
            "Taption/UI/Release/ChapterNavigationListPanelView.swift",
            "Taption/UI/Release/WaveformVADRunPopupView.swift",
            "Taption/UI/Release/SubtitleStylePanelView.swift",
            "Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift"
        ] {
            let source = try sourceText(path)
            #expect(source.contains("PopupViewportPolicy.primaryEditorLayout("))
            #expect(source.contains("PrimaryEditorPopupScrim("))
        }

        let scrim = try sourceText("Taption/UI/Common/TaptionControlMetrics.swift")
        #expect(scrim.contains("struct PrimaryEditorPopupScrim: View"))
        #expect(scrim.contains("EditorBottomMenuLayoutMetrics.minimumPadHeight"))
        #expect(scrim.contains("EditorBottomMenuLayoutMetrics.minimumPhoneHeight"))
        #expect(scrim.contains(".allowsHitTesting(false)"))
    }

    @Test func chapterSubtitleAutoCaptionAndSettingsReplaceOneAnotherFromTheBottomMenu() throws {
        let source = try sourceText("Taption/UI/Release/EditorCanvasView+MainMenuWidgets.swift")
        #expect(
            BottomMenuActionPreparationPolicy.preparation(for: .youTubeChapters)
                == .popup(.chapterList, clearsActiveSubtitleSelectionMove: true)
        )
        #expect(source.contains("case chapterList"))
        #expect(source.contains("prepareBottomMenuAction(.youTubeChapters)"))
        #expect(source.contains("case .chapterList: return .chapterList"))
        #expect(source.contains("if popup != .chapterList"))
        #expect(source.contains("onDismissChapterNavigationList()"))

        let canvas = try sourceText("Taption/UI/Release/EditorCanvasView.swift")
        #expect(canvas.contains("BottomMenuSelectionPolicy.selectedItemID"))
        #expect(canvas.contains("isChapterListPresented: isChapterNavigationListPresented"))

        let content = try sourceText("Taption/ContentView.swift")
        #expect(content.contains(
            "isChapterNavigationListPresented: model.isChapterNavigationListPresented"
        ))
        #expect(content.contains("model.isChapterNavigationListPresented = false"))
    }

    @Test func phoneMenusPlaceChaptersImmediatelyAfterVoice() throws {
        // Phase 1 tab bar (owner batch 2026-08-04 #10): the video-overlay
        // hamburger and the footer overflow menu are retired; the single phone
        // entry point is now the 챕터 tab, still 음성 오른쪽 as the owner asked.
        // PhoneTabBarCatalog is the layout authority the view consumes.
        let tabs = PhoneTabBarCatalog.tabActionIDs
        let voice = try #require(tabs.firstIndex(of: .voice))
        let chapters = try #require(tabs.firstIndex(of: .youTubeChapters))
        let style = try #require(tabs.firstIndex(of: .style))
        #expect(chapters == voice + 1)
        #expect(chapters < style)
        #expect(
            PhoneTabBarCatalog.accessibilityID(for: .youTubeChapters)
                == "button.youtube_chapters"
        )

        let source = try sourceText("Taption/UI/Release/Phone/PhoneBottomMenuBarView.swift")
        let slice = try sourceSlice(
            in: source,
            from: "private func phoneTabItem(",
            to: "private func tabButton("
        )
        let voiceTab = try #require(slice.range(of: "AppUIStrings.voiceMenuTitle"))
        let chaptersTab = try #require(slice.range(of: "AppUIStrings.youTubeChaptersMenuTitle"))
        let styleTab = try #require(slice.range(of: "AppUIStrings.styleMenuTitle"))
        #expect(voiceTab.lowerBound < chaptersTab.lowerBound)
        #expect(chaptersTab.lowerBound < styleTab.lowerBound)
        // One tap opens the list straight from the tab.
        #expect(slice.contains("onShowChapterList"))
        // Owner 07-30: the duplicate YouTube copy row is gone from the
        // bottom menus — copying now happens only inside the chapter list.
        #expect(!source.contains("button.chapters.copy"))
        #expect(!source.contains("AppUIStrings.chapterCopyMenuTitle"))
    }

    // MARK: - the empty state is not a dead end

    @Test func emptyChapterPanelOffersTheNextStep() throws {
        let source = try sourceText("Taption/UI/Release/ChapterNavigationListPanelView.swift")
        let emptyBranch = try sourceSlice(
            in: source,
            from: "if entries.isEmpty {",
            to: "} else {"
        )
        // Guidance stays in the empty content region. The action itself lives
        // in the common bottom footer, tested above.
        #expect(emptyBranch.contains("AppUIStrings.chapterListEmptyMessage"))
        #expect(emptyBranch.contains("label.chapters.empty"))
        #expect(!emptyBranch.contains("button.chapters.add_at_playhead"))

        // Palette tokens only — no colour literals in the surface we touched.
        #expect(!emptyBranch.contains("Color(red:"))
        #expect(!emptyBranch.contains("Color(white:"))
        #expect(!emptyBranch.contains("#colorLiteral"))
        #expect(emptyBranch.contains("editorInterfaceSettings.palette"))
    }

    @Test func emptyStateCopyNamesTheNextAction() {
        // The guidance has to say what a chapter is and what to do next; the
        // original one-liner ("Add a chapter title to a marker") pointed at a
        // surface the reader could not find.
        let english = AppUIStrings.chapterListEmptyMessage
        #expect(english.contains("marker"))
        #expect(english.contains("playhead"))
        #expect(english.count > 60)
    }

    @Test func chapterListAndMemoEditorBlockVideoStageAndExpandEditDeleteHitTargets() throws {
        let primaryWidgets = try sourceText("Taption/UI/Release/EditorCanvasView+PrimaryPanelWidgets.swift")
        #expect(primaryWidgets.contains("EditorModalInputBlockPolicy.isVideoStageInputEnabled("))
        #expect(primaryWidgets.contains("isChapterNavigationListPresented: isChapterNavigationListPresented"))

        let contentView = try sourceText("Taption/ContentView.swift")
        #expect(contentView.contains("hasChapterMarkerMemoPopup: pendingChapterMarkerMemo != nil"))

        let panel = try sourceText("Taption/UI/Release/ChapterNavigationListPanelView.swift")
        let rowSlice = try sourceSlice(
            in: panel,
            from: "HStack(spacing: 4) {",
            to: "        .padding(.horizontal, 12)"
        )
        let contentShapeCount = rowSlice.components(separatedBy: ".contentShape(Rectangle())").count - 1
        #expect(contentShapeCount == 2)
    }

    // MARK: - helpers

    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8)
    }

    private func sourceSlice(
        in source: String,
        from startNeedle: String,
        to endNeedle: String
    ) throws -> Substring {
        let start = try #require(source.range(of: startNeedle), Comment(rawValue: startNeedle))
        let end = try #require(
            source.range(of: endNeedle, range: start.upperBound..<source.endIndex),
            Comment(rawValue: endNeedle)
        )
        return source[start.upperBound..<end.lowerBound]
    }
}
