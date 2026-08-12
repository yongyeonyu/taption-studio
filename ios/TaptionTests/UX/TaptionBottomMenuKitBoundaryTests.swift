import Foundation
import Testing
@testable import Taption

struct TaptionBottomMenuKitBoundaryTests {
    @Test func packageOwnsCatalogSelectionAndPreparationWithoutAppUI() throws {
        let catalog = try Self.source(
            "Packages/TaptionBottomMenuKit/Sources/TaptionBottomMenuKit/BottomMenuCatalog.swift"
        )
        let routing = try Self.source(
            "Packages/TaptionBottomMenuKit/Sources/TaptionBottomMenuKit/BottomMenuRoutingPolicy.swift"
        )
        let appPresentation = try Self.source(
            "Taption/UX/Release/BottomMenuPresentation.swift"
        )

        #expect(catalog.contains("public enum PadBottomMenuCatalog"))
        #expect(catalog.contains("public enum PhoneTabBarCatalog"))
        #expect(routing.contains("public enum BottomMenuSelectionPolicy"))
        #expect(routing.contains("public enum BottomMenuActionPreparationPolicy"))
        #expect(!catalog.contains("AppUIStrings"))
        #expect(!routing.contains("ContentViewModel"))
        #expect(!catalog.contains("import SwiftUI"))
        #expect(!routing.contains("import UIKit"))
        #expect(appPresentation.contains("import TaptionBottomMenuKit"))
        #expect(!appPresentation.contains("enum BottomMenuItemID"))
        #expect(!appPresentation.contains("enum BottomMenuProgressPresentation"))
    }

    @Test func padAndPhoneViewsConsumePackageCatalogs() throws {
        let pad = try Self.source(
            "Taption/UI/Release/Pad/PadBottomMenuBarView.swift"
        )
        let phone = try Self.source(
            "Taption/UI/Release/Phone/PhoneBottomMenuBarView.swift"
        )
        let canvas = try Self.source(
            "Taption/UI/Release/EditorCanvasView.swift"
        )
        let actionAdapter = try Self.source(
            "Taption/UI/Release/EditorCanvasView+MainMenuWidgets.swift"
        )

        #expect(pad.contains("PadBottomMenuCatalog.leftItemIDs"))
        #expect(pad.contains("PadBottomMenuCatalog.visibleRightItemIDs"))
        #expect(phone.contains("PhoneTabBarCatalog.tabActionIDs"))
        #expect(canvas.contains("BottomMenuSelectionPolicy.selectedItemID"))
        #expect(actionAdapter.contains("BottomMenuActionPreparationPolicy.preparation"))
        #expect(actionAdapter.contains("phoneMoreMenuPreparation"))
    }

    @Test func xcodeLinksBottomMenuKitToAppAndTestTargets() throws {
        let project = try Self.source("taption.xcodeproj/project.pbxproj")

        #expect(project.contains("relativePath = Packages/TaptionBottomMenuKit;"))
        #expect(project.contains("productName = TaptionBottomMenuKit;"))
        #expect(
            project.components(
                separatedBy: "TaptionBottomMenuKit in Frameworks"
            ).count - 1 == 6
        )
    }

    private static func source(_ relativePath: String) throws -> String {
        try String(
            contentsOf: iosRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
