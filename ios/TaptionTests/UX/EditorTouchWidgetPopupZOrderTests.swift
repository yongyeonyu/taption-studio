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

    /// Voice input is a direct trackpad mode. It must not mount a popup that
    /// consumes the drag surface while recognition is active.
    @Test func voiceModeDoesNotMountSpeechPanelOnTheTrackpad() throws {
        let source = try panelsSource()
        #expect(!source.contains("VoiceInputSpeechPanelView("))
        #expect(source.contains("mode: voiceSurfaceState.specialMode"))
        #expect(source.contains("specialAreaRemainsEnabled"))
        #expect(source.contains(".allowsHitTesting(!isTouchWidgetPopupPresented)"))
        #expect(source.contains("ContextHelpBadgePolicy.edgeInset"))
    }

    @Test func directVoiceTapPresentsAndStartsRecognitionInTheSameCallback() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/EditorCanvasView+VoiceInput.swift"
            ),
            encoding: .utf8
        )
        let entry = try #require(source.range(of: "func beginDirectVoiceInputMode(targetSegmentID: UUID)"))
        let present = try #require(
            source.range(
                of: "onPresentVoiceInputSpeechSession(targetSegmentID)",
                range: entry.upperBound..<source.endIndex
            )
        )
        let start = try #require(
            source.range(
                of: "onStartVoiceInputSpeechSession()",
                range: present.upperBound..<source.endIndex
            )
        )
        #expect(present.lowerBound < start.lowerBound)
    }

    @Test func directVoiceSessionDoesNotMountAnOutsideDismissSurfaceOverTrackpad() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/EditorCanvasView+Popups.swift"
            ),
            encoding: .utf8
        )
        let start = try #require(
            source.range(of: "func outsideEditorPanelDismissOverlay(")
        )
        let end = try #require(
            source.range(
                of: "func subtitleSplitOutsideDismissOverlay()",
                range: start.upperBound..<source.endIndex
            )
        )
        let overlay = String(source[start.lowerBound..<end.lowerBound])

        #expect(overlay.contains("if isVoiceInputBoundaryPanelVisible"))
        #expect(!overlay.contains("if isVoiceInputPanelVisible"))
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
