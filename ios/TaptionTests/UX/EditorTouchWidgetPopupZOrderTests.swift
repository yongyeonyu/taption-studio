import Foundation
import Testing
@testable import Taption

/// Owner 2026-08-05: "메뉴 하단 음성을 누르면 팝업이 나오는데 '?' 도움말 버튼보다
/// 앞에 나오게 해줘. 지금 '?' 버튼이 가림."
struct EditorTouchWidgetPopupZOrderTests {
    @Test func voicePanelPaintsInFrontOfTheTrackpad() {
        #expect(
            EditorTouchWidgetPopupZOrder.popupIsInFrontOfTrackpad(
                EditorTouchWidgetPopupZOrder.voicePanel
            )
        )
        #expect(
            EditorTouchWidgetPopupZOrder.voicePanel
                > EditorTouchWidgetPopupZOrder.trackpadSurface
        )
    }

    @Test func retiredContextHelpBadgeHasNoZOrderContract() throws {
        let source = try zOrderSource()
        #expect(!source.contains("contextHelpBadge"))
        #expect(!source.contains("ContextHelpBadge"))
    }

    /// Voice input is a direct trackpad mode. It must not mount a popup that
    /// consumes the drag surface while recognition is active.
    @Test func voiceModeDoesNotMountSpeechPanelOnTheTrackpad() throws {
        let source = try panelsSource()
        #expect(!source.contains("VoiceInputSpeechPanelView("))
        #expect(source.contains("mode: voiceSurfaceState.specialMode"))
        #expect(source.contains("specialAreaRemainsEnabled"))
        #expect(source.contains(".allowsHitTesting(!isTouchWidgetPopupPresented)"))
        // Owner 2026-09-16: the trackpad must NOT host a `?` badge any more —
        // it is the app's busiest scrub surface, and its guide now lives in the
        // main Help screen. All context-help badges are retired.
        #expect(!source.contains("ContextHelpBadgeOverlay(surface:"))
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

    private func zOrderSource() throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UX/Release/EditorTouchWidgetPopupZOrder.swift"
            ),
            encoding: .utf8
        )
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
