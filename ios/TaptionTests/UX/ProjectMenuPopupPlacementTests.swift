import Foundation
import SwiftUI
import Testing
@testable import Taption

/// Owner 2026-08-05: "하단 프로젝트를 누르면 팝업이 왼족 하단 정렬로 열리게."
///
/// The popup already rose out of the bottom menu band; what it did not do was
/// sit on the LEFT. The horizontal anchor is the only thing that moved, and it
/// moved for this popup alone.
struct ProjectMenuPopupPlacementTests {
    @Test func projectPopupAnchorsToTheBottomLeadingCorner() throws {
        #expect(ProjectMenuPopupPlacement.alignment == .bottomLeading)
        #expect(ProjectMenuPopupPlacement.cardWidth == 300)
        // PHNCHR1105: a portrait iPhone card spans the width between the insets.
        let inset = ProjectMenuPopupPlacement.leadingInset
        #expect(ProjectMenuPopupPlacement.cardWidth(containerWidth: 402) == 402 - inset * 2)
        #expect(ProjectMenuPopupPlacement.cardWidth(containerWidth: 768) == 300)
        #expect(
            ProjectMenuPopupPlacement.leadingInset
                == TaptionDesignMetrics.standardPadding
        )
        // The bottom edge is unchanged: one menu band plus the standard margin,
        // so the card still rises out of the button that opened it.
        #expect(
            ProjectMenuPopupPlacement.bottomInset
                == TaptionControlMetrics.minimumTouchTargetHeight
                    + TaptionDesignMetrics.standardPadding
        )

        let source = try sharedSource()
        let popup = try #require(
            slice(of: "ProjectMenuPopupView", in: source),
            "ProjectMenuPopupView moved — this placement pin is now blind."
        )
        #expect(popup.contains("ZStack(alignment: .bottomLeading)"))
        #expect(popup.contains(".padding(.leading, ProjectMenuPopupPlacement.leadingInset)"))
        #expect(popup.contains(".padding(.bottom, ProjectMenuPopupPlacement.bottomInset)"))
        // The centered anchor is gone.
        #expect(!popup.contains("ZStack(alignment: .bottom) {"))
    }

    /// Scoped change: the sibling popup that shares this visual language keeps
    /// the placement it shipped with, so "left" did not leak across the app.
    @Test func phoneMoreMenuPopupKeepsItsOwnPlacement() throws {
        let source = try sharedSource()
        let popup = try #require(
            slice(of: "PhoneMoreMenuPopupView", in: source),
            "PhoneMoreMenuPopupView moved — this negative pin is now blind."
        )
        // IPHN019A1: the phone More menu is a bottom-edge sheet.
        #expect(popup.contains("TaptionPhoneSheet("))
        #expect(!popup.contains("ProjectMenuPopupPlacement"))
    }

    /// The presentation side is untouched: the popup is still hosted by the
    /// same overlay and still closes through the same three actions.
    @Test func projectPopupPresentationIsUnchanged() throws {
        let hostSource = try source("Taption/UI/Release/EditorCanvasView+Popups.swift")
        #expect(hostSource.contains("if isProjectMenuPopupPresented {"))
        #expect(hostSource.contains("ProjectMenuPopupView("))
        #expect(hostSource.contains("onPresentProjectExport:"))
        #expect(hostSource.contains("onImportProjectFile:"))
        #expect(hostSource.contains("onOpenProjectFile:"))
    }

    private func sharedSource() throws -> String {
        try source("Taption/UI/Common/SharedEditorBottomMenuViews.swift")
    }

    private static let iosRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    private func source(_ path: String) throws -> String {
        try String(
            contentsOf: Self.iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }

    private func slice(of typeName: String, in fileSource: String) -> String? {
        guard let start = fileSource.range(of: "struct \(typeName): View {") else {
            return nil
        }
        let rest = fileSource[start.upperBound...]
        guard let next = rest.range(of: "\nstruct ") else { return String(rest) }
        return String(rest[rest.startIndex..<next.lowerBound])
    }
}
