import Foundation
import Testing
@testable import TaptionBottomMenuKit

struct TaptionBottomMenuKitTests {
    @Test func packageContractVersionIsStable() {
        #expect(TaptionBottomMenuKitVersion.current == "01.01.00")
    }

    @Test func padCatalogPinsHomeThroughHelpAndVoiceVisibility() {
        #expect(PadBottomMenuCatalog.homeItemID == .exit)
        #expect(
            PadBottomMenuCatalog.leftItemIDs
                == [.exit, .openFiles, .openVideo, .openProject, .save, .subtitleExport]
        )
        #expect(
            PadBottomMenuCatalog.rightItemIDs
                == [.voice, .youTubeChapters, .style, .stt, .settings, .help]
        )
        #expect(
            !PadBottomMenuCatalog.visibleRightItemIDs(
                showsVoiceMenu: false
            ).contains(.voice)
        )
        let visible = PadBottomMenuCatalog.visibleItemIDs(showsVoiceMenu: true)
        #expect(visible.count == Set(visible).count)
        #expect(visible.first == .exit)
        #expect(visible.last == .help)
    }

    @Test func phoneCatalogPartitionsEveryActionExactlyOnce() {
        let combined = PhoneTabBarCatalog.tabActionIDs
            + PhoneTabBarCatalog.moreMenuActionIDs
        #expect(combined.count == Set(combined).count)
        #expect(Set(combined) == PhoneTabBarCatalog.legacyReachableActionIDs)
        #expect(
            PhoneTabBarCatalog.tabActionIDs
                == [.openFiles, .voice, .youTubeChapters, .style, .stt]
        )
        #expect(PhoneTabBarCatalog.moreMenuActionIDs.contains(.subtitleExport))
        #expect(
            PhoneTabBarCatalog.bottomMenuItemID(for: .subtitleExport)
                == .subtitleExport
        )
    }

    @Test func phoneMappingAndAutomationIdentifiersStayStable() {
        #expect(PhoneTabBarCatalog.bottomMenuItemID(for: .projectOpen) == .openProject)
        #expect(PhoneTabBarCatalog.bottomMenuItemID(for: .fcpxmlIPad) == .fcpxml)
        #expect(PhoneTabBarCatalog.accessibilityID(for: .openFiles) == "File")
        #expect(
            PhoneTabBarCatalog.accessibilityID(for: .youTubeChapters)
                == "button.youtube_chapters"
        )
        #expect(
            PhoneTabBarCatalog.accessibilityID(for: .subtitleExport)
                == "button.phone_more_menu.subtitle_export"
        )
        var identifiers = PhoneTabBarActionID.allCases.map {
            PhoneTabBarCatalog.accessibilityID(for: $0)
        }
        identifiers.append(PhoneTabBarCatalog.moreButtonAccessibilityID)
        #expect(identifiers.count == Set(identifiers).count)
    }

    @Test func selectionPolicyKeepsExistingPriority() {
        let allActive = BottomMenuSelectionState(
            hasUnsavedChanges: true,
            isSettingsPresented: true,
            isProjectMenuPresented: true,
            isSubtitleExportPresented: false,
            isSubtitleStylePresented: true,
            isAutoCaptionPresented: true,
            isChapterListPresented: true,
            isVoiceActive: true
        )
        #expect(BottomMenuSelectionPolicy.selectedItemID(for: allActive) == .save)

        var state = allActive
        state.hasUnsavedChanges = false
        #expect(BottomMenuSelectionPolicy.selectedItemID(for: state) == .settings)
        state.isSettingsPresented = false
        #expect(BottomMenuSelectionPolicy.selectedItemID(for: state) == .openProject)
        state.isProjectMenuPresented = false
        #expect(BottomMenuSelectionPolicy.selectedItemID(for: state) == .style)
        state.isSubtitleStylePresented = false
        #expect(BottomMenuSelectionPolicy.selectedItemID(for: state) == .stt)
        state.isAutoCaptionPresented = false
        #expect(BottomMenuSelectionPolicy.selectedItemID(for: state) == .youTubeChapters)
        state.isChapterListPresented = false
        #expect(BottomMenuSelectionPolicy.selectedItemID(for: state) == .voice)
        state.isVoiceActive = false
        #expect(BottomMenuSelectionPolicy.selectedItemID(for: state) == nil)

        state.isSubtitleExportPresented = true
        #expect(BottomMenuSelectionPolicy.selectedItemID(for: state) == .subtitleExport)
    }

    @Test func actionPreparationSeparatesNavigationPopupsDirectAndAuxiliary() {
        #expect(BottomMenuActionPreparationPolicy.preparation(for: .openFiles) == .navigation)
        #expect(BottomMenuActionPreparationPolicy.preparation(for: .save) == .navigation)
        #expect(
            BottomMenuActionPreparationPolicy.preparation(for: .subtitleExport)
                == .popup(.subtitleExport, clearsActiveSubtitleSelectionMove: true)
        )
        #expect(
            BottomMenuActionPreparationPolicy.preparation(for: .openProject)
                == .popup(.projectMenu, clearsActiveSubtitleSelectionMove: true)
        )
        #expect(
            BottomMenuActionPreparationPolicy.preparation(for: .style)
                == .popup(.subtitleStyle, clearsActiveSubtitleSelectionMove: false)
        )
        #expect(BottomMenuActionPreparationPolicy.preparation(for: .voice) == .direct)
        #expect(BottomMenuActionPreparationPolicy.preparation(for: .help) == .auxiliary)
        #expect(BottomMenuActionPreparationPolicy.preparation(for: .exit) == .auxiliary)
    }

    @Test func progressPolicyPreservesPhoneAndPadBehavior() {
        #expect(BottomMenuProgressPresentation.showsInlineSTTProgress(isPhone: false))
        #expect(!BottomMenuProgressPresentation.showsInlineSTTProgress(isPhone: true))
        #expect(BottomMenuProgressPresentation.visibleFillFraction(0) == 0.22)
        #expect(BottomMenuProgressPresentation.visibleFillFraction(0.6) == 0.6)
        #expect(BottomMenuProgressPresentation.visibleFillFraction(2) == 1)
        #expect(
            !BottomMenuProgressPresentation.videoAnalysisIndicatorActive(
                isVADSpeechRegionLoading: true,
                clipAnalysisProgress: nil
            )
        )
    }

    @Test func statusMessageAndPhoneToastPoliciesStayInThePackage() {
        #expect(!BottomMenuStatusMessagePolicy.shouldEnqueue("  \n"))
        #expect(BottomMenuStatusMessagePolicy.severity(for: "Export 42%") == .progress)
        #expect(BottomMenuStatusMessagePolicy.severity(for: "Export failed") == .failure)
        #expect(BottomMenuStatusMessagePolicy.coalescingKey(for: "Export 42%") == "Export #%")
        #expect(PhoneStatusToastPolicy.visibleDuration(for: "Export 42%") == 1.6)
        #expect(PhoneStatusToastPolicy.visibleDuration(for: "Export failed") == 6)
    }

    @Test func packageCoreStaysIndependentOfAppAndAppleUIFrameworks() throws {
        let sourceRoot = Self.packageRoot
            .appendingPathComponent("Sources/TaptionBottomMenuKit")
        for fileURL in try FileManager.default.contentsOfDirectory(
            at: sourceRoot,
            includingPropertiesForKeys: nil
        ) where fileURL.pathExtension == "swift" {
            let source = try String(contentsOf: fileURL, encoding: .utf8)
            #expect(!source.contains("import SwiftUI"))
            #expect(!source.contains("import UIKit"))
            #expect(!source.contains("import AppKit"))
            #expect(!source.contains("AppUIStrings"))
            #expect(!source.contains("ContentViewModel"))
        }
    }

    private static var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
