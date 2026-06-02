import CoreGraphics
import Foundation
import Testing
@testable import iPadSubtitleEditor

struct KeyboardNavigationOverlayPolicyTests {
    @Test func forcedModeParsingAcceptsEditorAndTimelineHandles() {
        #expect(KeyboardNavigationOverlayMode(forcedEnvironmentValue: "subtitleEditor") == .subtitleEditor)
        #expect(KeyboardNavigationOverlayMode(forcedEnvironmentValue: "timeline") == .timeline)
        #expect(KeyboardNavigationOverlayMode(forcedEnvironmentValue: "unknown") == nil)
    }

    @Test func resolvedCenterStaysAboveKeyboardBounds() {
        let container = CGSize(width: 1194, height: 834)
        let center = KeyboardNavigationOverlayPolicy.resolvedCenter(
            preferred: CGPoint(x: 2000, y: 2000),
            in: container,
            keyboardHeight: 320
        )

        #expect(center.x <= container.width - KeyboardNavigationOverlayPolicy.overlaySize.width / 2 - KeyboardNavigationOverlayPolicy.edgePadding)
        #expect(center.y <= container.height - KeyboardNavigationOverlayPolicy.overlaySize.height / 2 - KeyboardNavigationOverlayPolicy.bottomPadding)
    }

    @Test func adjacentEditableSubtitleSkipsGapRows() {
        let subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "One"),
            SubtitleSegment(index: 2, start: 1, end: 2, text: "", isGap: true),
            SubtitleSegment(index: 3, start: 2, end: 3, text: "Two"),
            SubtitleSegment(index: 4, start: 3, end: 4, text: "Three")
        ]

        #expect(
            KeyboardNavigationOverlayPolicy.adjacentEditableSubtitleID(
                in: subtitles,
                currentID: subtitles[0].id,
                direction: .down
            ) == subtitles[2].id
        )
        #expect(
            KeyboardNavigationOverlayPolicy.adjacentEditableSubtitleID(
                in: subtitles,
                currentID: subtitles[3].id,
                direction: .up
            ) == subtitles[2].id
        )
    }

    @Test func nextClampedCenterIgnoresTinyMovementAndClampsLargeMovement() {
        let container = CGSize(width: 1024, height: 768)
        let origin = CGPoint(x: 512, y: 220)

        #expect(
            KeyboardNavigationOverlayPolicy.nextClampedCenter(
                origin: origin,
                translation: CGSize(width: 0.005, height: 0.005),
                in: container,
                keyboardHeight: 300
            ) == nil
        )

        let moved = KeyboardNavigationOverlayPolicy.nextClampedCenter(
            origin: origin,
            translation: CGSize(width: 900, height: 900),
            in: container,
            keyboardHeight: 300
        )
        #expect(moved != nil)
        if let moved {
            #expect(moved.x <= container.width - KeyboardNavigationOverlayPolicy.overlaySize.width / 2 - KeyboardNavigationOverlayPolicy.edgePadding)
            #expect(moved.y <= container.height - KeyboardNavigationOverlayPolicy.overlaySize.height / 2 - KeyboardNavigationOverlayPolicy.bottomPadding)
        }
    }

    @Test func nextClampedCenterUsesLowDeltaThresholdForRealtimeDrag() {
        let container = CGSize(width: 1024, height: 768)
        let origin = CGPoint(x: 512, y: 220)
        let moved = KeyboardNavigationOverlayPolicy.nextClampedCenter(
            origin: origin,
            translation: CGSize(width: 0.05, height: 0.05),
            in: container,
            keyboardHeight: 300
        )
        #expect(moved != nil)
    }

    @Test func moveDragArmsOnlyAfterHalfSecondLongPress() {
        #expect(KeyboardNavigationOverlayPolicy.moveArmLongPressDuration == 0.5)
        #expect(!KeyboardNavigationOverlayPolicy.isMoveDragArmed(pressDuration: 0.49))
        #expect(KeyboardNavigationOverlayPolicy.isMoveDragArmed(pressDuration: 0.5))
        #expect(KeyboardNavigationOverlayPolicy.isMoveDragArmed(pressDuration: 0.75))
    }
}
