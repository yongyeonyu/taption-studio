import Foundation
import TaptionBottomMenuKit
import Testing
@testable import Taption

/// Phase 1 of the iPhone portrait restructure (owner batch 2026-08-04 #10):
/// the phone bottom bar becomes a tab bar (파일·음성·챕터·자막·자동 + 더보기)
/// and 더보기 absorbs 영상 분석·설정·도움말·저장 plus every action the retired
/// video-overlay hamburger carried. These tests pin the owner-confirmed 1:1
/// mapping: every menu action reachable on phone BEFORE the restructure
/// appears exactly once across the tab bar + 더보기 popup afterwards.
struct PhoneTabBarCatalogTests {
    /// The complete phone action surface, enumerated explicitly. This is the
    /// union of:
    /// - the footer overflow menu (File, Video, Project ×3, Save, FCPXML ×3,
    ///   Luma, Voice, Chapters, Caption, Auto Caption, Home, Settings, Help),
    /// - the footer Home button (same `exit` action), and
    /// - the video-overlay hamburger (same action set as the overflow menu).
    /// Duplicates across those three surfaces shared one action closure, so
    /// the reachable-action union plus the phone subtitle-export route is
    /// these 18 ids.
    ///
    /// Video Analysis was a separate legacy id. The owner menu merge did not
    /// drop it —
    /// it stopped being an action of its own: 영상 분석 is now a set of tabs
    /// inside 자동 자막 (`stt`), which the tab bar already exposes, so exactly
    /// one entry point reaches it.
    private static let legacyPhoneActionIDs: Set<PhoneTabBarActionID> = [
        .openFiles, .openVideo,
        .projectExport, .projectImport, .projectOpen,
        .save, .subtitleExport,
        .fcpxmlIPad, .fcpxmlMacBook, .fcpxmlExcludeVideo,
        .luma,
        .voice, .youTubeChapters, .style, .stt,
        .exit, .settings, .help
    ]

    @Test func legacyCatalogEnumeratesEveryPreRestructurePhoneAction() {
        #expect(PhoneTabBarCatalog.legacyReachableActionIDs == Self.legacyPhoneActionIDs)
        #expect(Set(PhoneTabBarActionID.allCases) == Self.legacyPhoneActionIDs)
        // The merged menu keeps exactly ONE 자동 자막 entry, and 영상 분석 is not
        // a second one.
        #expect(PhoneTabBarCatalog.tabActionIDs.filter { $0 == .stt }.count == 1)
        #expect(!PhoneTabBarCatalog.moreMenuActionIDs.contains(.stt))
    }

    /// The owner-approved 1:1 mapping: no legacy action lost, none duplicated
    /// between the tab bar and the 더보기 popup, none invented.
    @Test func everyLegacyActionAppearsExactlyOnceAcrossTabBarAndMoreMenu() {
        let combined = PhoneTabBarCatalog.tabActionIDs + PhoneTabBarCatalog.moreMenuActionIDs
        #expect(combined.count == Set(combined).count, "an action is mapped twice")
        #expect(Set(combined) == PhoneTabBarCatalog.legacyReachableActionIDs)
        for actionID in Self.legacyPhoneActionIDs {
            let occurrences = combined.filter { $0 == actionID }.count
            #expect(occurrences == 1, "\(actionID.rawValue) appears \(occurrences) times")
        }
    }

    @Test func tabsAreTheApprovedFiveAndMoreMenuAbsorbsTheNamedQuartet() {
        // 파일·음성·챕터·자막·자동, with 챕터 immediately right of 음성
        // (owner placement preserved from the pre-restructure menus).
        #expect(
            PhoneTabBarCatalog.tabActionIDs
                == [.openFiles, .voice, .youTubeChapters, .style, .stt]
        )
        // 더보기 holds 설정·도움말·저장 …
        for actionID in [PhoneTabBarActionID.settings, .help, .save, .subtitleExport] {
            #expect(PhoneTabBarCatalog.moreMenuActionIDs.contains(actionID))
        }
        // … plus every remaining hamburger item, including Home.
        for actionID in [
            PhoneTabBarActionID.openVideo, .projectExport, .projectImport,
            .projectOpen, .fcpxmlIPad, .fcpxmlMacBook, .fcpxmlExcludeVideo,
            .luma, .exit
        ] {
            #expect(PhoneTabBarCatalog.moreMenuActionIDs.contains(actionID))
        }
    }

    /// Owner constraint: every accessibilityIdentifier already targeted by
    /// automation keeps its exact value across the restructure.
    @Test func preservedAccessibilityIdentifiersSurviveTheRestructure() {
        #expect(
            PhoneTabBarCatalog.accessibilityID(for: .openFiles)
                == AppUIStrings.openFilesMenuTitle
        )
        #expect(
            PhoneTabBarCatalog.accessibilityID(for: .youTubeChapters)
                == "button.youtube_chapters"
        )
        #expect(PhoneTabBarCatalog.accessibilityID(for: .exit) == "button.exit")
        #expect(
            PhoneTabBarCatalog.accessibilityID(for: .subtitleExport)
                == "button.phone_more_menu.subtitle_export"
        )

        // Identifiers stay unique across the whole surface (tab bar + 더보기
        // + the 더보기 button itself), so XCUI queries are unambiguous.
        var identifiers = PhoneTabBarActionID.allCases.map {
            PhoneTabBarCatalog.accessibilityID(for: $0)
        }
        identifiers.append(PhoneTabBarCatalog.moreButtonAccessibilityID)
        #expect(identifiers.count == Set(identifiers).count)
    }

    @Test func selectionIdentityRoutesAbsorbedPopupsToTheMoreTab() {
        // The 더보기 tab lights up exactly for the selection ids of actions it
        // absorbed; tab actions keep their own underline identity.
        for actionID in PhoneTabBarCatalog.moreMenuActionIDs {
            #expect(
                PhoneTabBarCatalog.moreMenuHighlightSelectionIDs.contains(
                    PhoneTabBarCatalog.bottomMenuItemID(for: actionID)
                )
            )
        }
        for actionID in PhoneTabBarCatalog.tabActionIDs {
            #expect(
                !PhoneTabBarCatalog.moreMenuHighlightSelectionIDs.contains(
                    PhoneTabBarCatalog.bottomMenuItemID(for: actionID)
                ),
                "\(actionID.rawValue) is a tab and must not light 더보기"
            )
        }
    }

    // MARK: - the views actually consume the mapping

    @Test func tabBarConsumesTheCatalogAndTheHamburgerIsRetired() throws {
        let phone = try Self.sourceText(
            "Taption/UI/Release/Phone/PhoneBottomMenuBarView.swift"
        )
        // Mapping proven above ⇒ the hamburger and its overlay mount are gone.
        #expect(!phone.contains("PhoneVideoOverlayMainMenuButton"))
        #expect(phone.contains("PhoneTabBarCatalog"))
        // Phase 1 hit-target floor for the new tabs.
        #expect(phone.contains("TaptionControlMetrics.minimumTouchTargetHeight"))
        // Transport chrome untouched (Phase 2 owns the pill).
        #expect(phone.contains("FooterVideoTransportControlsView"))
        #expect(phone.contains("shuttleGuidePlacement: usesTopPlaybackLane ? .below : .above"))

        for path in [
            "Taption/UI/Release/EditorCanvasView+MainMenuWidgets.swift",
            "Taption/UI/Release/EditorCanvasView+PrimaryPanelWidgets.swift"
        ] {
            #expect(
                try !Self.sourceText(path).contains("PhoneVideoOverlayMainMenuButton"),
                "\(path) still mounts the retired hamburger"
            )
        }

        let shared = try Self.sourceText(
            "Taption/UI/Common/SharedEditorBottomMenuViews.swift"
        )
        #expect(shared.contains("struct PhoneMoreMenuPopupView: View"))
        #expect(shared.contains("popup.phone_more_menu"))
        #expect(shared.contains("PhoneTabBarCatalog.moreMenuActionIDs"))
        #expect(shared.contains("case .subtitleExport:"))
        #expect(shared.contains("onSubtitleStyleExport"))

        let popups = try Self.sourceText(
            "Taption/UI/Release/EditorCanvasView+Popups.swift"
        )
        #expect(popups.contains("onSubtitleStyleExport:"))
        #expect(popups.contains("isSubtitleStyleExportPopupPresented = true"))
    }

    @Test func compactTabBarFitsFiveActionsAndMoreInEqualFingerSlots() {
        let itemWidth = PhoneTabBarLayoutPolicy.itemWidth(
            containerWidth: 375,
            horizontalInset: 14 + 12,
            itemCount: PhoneTabBarCatalog.tabActionIDs.count + 1
        )

        #expect(itemWidth >= 44)
        #expect(
            abs(
                itemWidth * CGFloat(PhoneTabBarCatalog.tabActionIDs.count + 1)
                    + CGFloat((14 + 12) * 2)
                    - 375
            ) < 0.001
        )
    }

    @Test func tabBarSlotsWithSaveAndExportStayFingerSized() {
        // Five tabs, save, export and More on the narrowest supported phone.
        let itemWidth = PhoneTabBarLayoutPolicy.itemWidth(
            containerWidth: 375,
            horizontalInset: 4,
            itemCount: PhoneTabBarCatalog.tabActionIDs.count + 2 + 1
        )
        #expect(itemWidth >= 44)
    }

    @Test func portraitHistoryStaysInTheKeyColumnAndLandscapeKeepsItInTheTabRow() throws {
        let bar = try Self.sourceText(
            "Taption/UI/Release/Phone/PhoneBottomMenuBarView.swift"
        )
        #expect(bar.contains("let tabQuickIcons = quickIcons(showsHistory: !compact)"))
        #expect(bar.contains("if showsHistory, let onUndo"))
        #expect(bar.contains("if showsHistory, let onRedo"))
        #expect(bar.contains("onUndo: locksPlaybackTransportToKeyboardEdge ? onUndo : nil"))
        #expect(PhoneTransportCompactActions.buttonCount(isExpanded: false) == 5)
        #expect(PhoneTransportCompactActions.buttonCount(isExpanded: false, keepsUndo: true) == 6)
        #expect(
            PhoneTransportCompactActions.buttonCount(isExpanded: true, keepsUndo: true)
                == PhoneTransportCompactActions.expandedButtonCount
        )
    }

    // MARK: - phone status toasts ride the ONE center-toast lane

    @Test func phoneStatusToastsExtendTheExistingCenterToastLane() throws {
        let actions = try Self.sourceText(
            "Taption/UI/Release/EditorCanvasView+Actions.swift"
        )
        let statusToastBody = try Self.sourceSlice(
            in: actions,
            from: "func presentPhoneStatusToast(",
            to: "func focusSubtitleSliceEditTarget("
        )
        // The entry point delegates to the shared lane — no parallel state,
        // no second toast system.
        #expect(statusToastBody.contains("presentCenterToast("))
        #expect(statusToastBody.contains("PhoneStatusToastPresentation"))
        #expect(statusToastBody.contains("userInterfaceIdiom == .phone"))
        #expect(!statusToastBody.contains("centerToastMessage ="))

        // The phone bottom bar no longer hosts the persistent status log; the
        // shared view itself survives for iPad, whose statusMessage source is
        // untouched.
        let phone = try Self.sourceText(
            "Taption/UI/Release/Phone/PhoneBottomMenuBarView.swift"
        )
        #expect(!phone.contains("BottomMenuStatusLogView"))
        #expect(!phone.contains("statusMessage"))
        let shared = try Self.sourceText(
            "Taption/UI/Common/SharedEditorBottomMenuViews.swift"
        )
        #expect(shared.contains("struct BottomMenuStatusLogView: View"))
        let pad = try Self.sourceText(
            "Taption/UI/Release/Pad/PadBottomMenuBarView.swift"
        )
        #expect(pad.contains("BottomMenuStatusLogView"))
    }

    @Test func statusToastPolicyFiltersIdleTextAndScalesDwellBySeverity() {
        // Same admission rule as the iPad footer log.
        #expect(!PhoneStatusToastPresentation.shouldPresent("  \n"))
        #expect(!PhoneStatusToastPresentation.shouldPresent(AppUIStrings.defaultStatusMessage))
        #expect(!PhoneStatusToastPresentation.shouldPresent(AppUIStrings.previewStatusMessage))
        #expect(PhoneStatusToastPresentation.shouldPresent(AppUIStrings.localProjectSavingMessage))

        // Failures linger, progress ticks stay brief, info sits between.
        let failure = PhoneStatusToastPresentation.visibleDuration(
            for: AppUIStrings.autosaveFailedMessage
        )
        let info = PhoneStatusToastPresentation.visibleDuration(for: "Subtitles closed.")
        let progress = PhoneStatusToastPresentation.visibleDuration(
            for: AppUIStrings.loadingWaveformProgressMessage
        )
        #expect(failure > info)
        #expect(info > progress)
        // Transient by contract: even a failure toast dwells for bounded time.
        #expect(failure <= BottomMenuStatusPresentation.failureVisibleDuration)
    }

    // MARK: - helpers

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

    private static func sourceSlice(
        in source: String,
        from start: String,
        to end: String
    ) throws -> String {
        guard let startRange = source.range(of: start),
              let endRange = source.range(of: end, range: startRange.upperBound..<source.endIndex)
        else {
            throw NSError(
                domain: "PhoneTabBarCatalogTests",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Missing source slice markers"]
            )
        }
        return String(source[startRange.lowerBound..<endRange.lowerBound])
    }
}
