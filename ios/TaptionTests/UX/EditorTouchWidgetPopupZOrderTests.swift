import Foundation
import Testing
@testable import Taption

/// Owner 2026-08-05: "메뉴 하단 음성을 누르면 팝업이 나오는데 '?' 도움말 버튼보다
/// 앞에 나오게 해줘. 지금 '?' 버튼이 가림."
struct EditorTouchWidgetPopupZOrderTests {
    @Test func voicePanelPaintsInFrontOfTheContextHelpBadge() {
        #expect(
            EditorTouchWidgetPopupZOrder.popupIsInFrontOfContextHelpBadge(
                EditorTouchWidgetPopupZOrder.voicePanel
            )
        )
        #expect(
            EditorTouchWidgetPopupZOrder.voicePanel
                > EditorTouchWidgetPopupZOrder.contextHelpBadge
        )
    }

    /// The badge was raised over, not lowered: with no popup on screen it still
    /// sits above the trackpad surface and keeps its own hit target.
    @Test func contextHelpBadgeIsNotDemotedBelowTheTrackpad() {
        #expect(EditorTouchWidgetPopupZOrder.contextHelpBadgeRemainsAboveTrackpad)
        #expect(
            EditorTouchWidgetPopupZOrder.contextHelpBadge
                > EditorTouchWidgetPopupZOrder.trackpadSurface
        )
        #expect(
            !EditorTouchWidgetPopupZOrder.popupIsInFrontOfContextHelpBadge(
                EditorTouchWidgetPopupZOrder.trackpadSurface
            )
        )
    }

    /// The structural half of the fix: a SwiftUI overlay always paints above
    /// the view it modifies, so the voice panel has to be a LATER overlay than
    /// the badge — being a child of the trackpad stack with a higher zIndex
    /// would not have worked. This pin fails if it is moved back inside.
    @Test func voicePanelIsMountedAfterTheBadgeOverlay() throws {
        let source = try panelsSource()

        let badgeMount = try #require(
            source.range(of: "ContextHelpBadgeOverlay(surface: .trackpad)"),
            "The trackpad help badge moved — this z-order pin is now blind."
        )
        let voiceMount = try #require(
            source.range(
                of: "VoiceInputSpeechPanelView(",
                range: badgeMount.upperBound..<source.endIndex
            ),
            "The voice panel is no longer mounted after the help badge."
        )
        #expect(voiceMount.lowerBound > badgeMount.upperBound)

        // It is an overlay, and it names the shared lane.
        let between = String(source[badgeMount.upperBound..<voiceMount.lowerBound])
        #expect(between.contains(".overlay(alignment: navigationWidgetAlignment)"))
        #expect(source.contains("EditorTouchWidgetPopupZOrder.voicePanel"))

        // The badge keeps its own presentation-aware hit gating; nothing about
        // it was weakened to make room.
        #expect(source.contains(".allowsHitTesting(!isTouchWidgetPopupPresented)"))
        #expect(source.contains("ContextHelpBadgePolicy.edgeInset"))
    }

    private func panelsSource() throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/VideoTimelinePanels.swift"
            ),
            encoding: .utf8
        )
    }
}
