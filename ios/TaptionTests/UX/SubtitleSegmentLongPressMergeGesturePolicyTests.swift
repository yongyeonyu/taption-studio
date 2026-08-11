import Foundation
import Testing
@testable import Taption

struct SubtitleSegmentLongPressMergeGesturePolicyTests {
    @Test func longPressEntryArmsWholeSegmentMoveForSubtitleBodyHold() {
        #expect(SubtitleSegmentLongPressMergeGesturePolicy.isEnabled)
    }

    @Test func longPressActivationUsesPointFourSecondHold() {
        #expect(SubtitleSegmentLongPressMergeGesturePolicy.activationDuration == 0.4)
        #expect(SubtitleSegmentLongPressMergeGesturePolicy.maximumTouchTravel == 18)
    }

    @Test func horizontalDragPastThresholdTargetsPreviousOrNext() {
        #expect(SubtitleSegmentLongPressMergeGesturePolicy.target(for: -24) == .previous)
        #expect(SubtitleSegmentLongPressMergeGesturePolicy.target(for: -48) == .previous)
        #expect(SubtitleSegmentLongPressMergeGesturePolicy.target(for: 24) == .next)
        #expect(SubtitleSegmentLongPressMergeGesturePolicy.target(for: 48) == .next)
    }

    @Test func smallHorizontalDragKeepsLongPressAsPreviewOnly() {
        #expect(SubtitleSegmentLongPressMergeGesturePolicy.target(for: -23.9) == nil)
        #expect(SubtitleSegmentLongPressMergeGesturePolicy.target(for: 0) == nil)
        #expect(SubtitleSegmentLongPressMergeGesturePolicy.target(for: 23.9) == nil)
    }

    @Test func timelineMoveOwnerEnforcesTheHorizontalThresholdBeforeMutation() throws {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let sourceURL = testFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(
                "Taption/UX/Release/SubtitleFrameTrackGestureManager+Merge.swift"
            )
        let source = try String(contentsOf: sourceURL, encoding: .utf8)
        #expect(!source.contains("let _ = translationX"))
        #expect(source.contains("below_horizontal_translation_threshold"))
        #expect(source.contains("SubtitleSegmentLongPressMergeGesturePolicy.direction("))
    }

    @Test func subtitleBodyHasOneLongPressMoveOwner() throws {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let iosRoot = testFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/SegmentTimelineBlockView.swift"
            ),
            encoding: .utf8
        )
        let realSegmentStart = try #require(
            source.range(of: "} else {\n                let segment = block.segment")
        )
        let realSegmentEnd = try #require(
            source[realSegmentStart.upperBound...].range(
                of: ".offset(x: bodyMoveVisualOffsetX)"
            )
        )
        let realSegmentBody = String(
            source[realSegmentStart.lowerBound..<realSegmentEnd.upperBound]
        )

        // UIKit owns tap/double-tap/hold/pan arbitration for a real subtitle
        // block. Mounting the legacy SwiftUI long press on the same block can
        // deliver two finish/cancel callbacks for one physical release.
        #expect(realSegmentBody.contains("TimelineSegmentTapRecognizerOverlay("))
        #expect(!realSegmentBody.contains("segmentLongPressMergeGesture"))
        // Its UIKit pan explicitly waits for the long press to fail. A second
        // SwiftUI surface-pan recognizer bypasses that arbitration and can pan
        // the timeline while the subtitle is being moved.
        #expect(!realSegmentBody.contains("segmentSurfacePanGesture"))
    }

    @Test func longPressMoveUsesWindowDeltaInsteadOfRelayoutSensitiveLocalDelta() throws {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let iosRoot = testFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/TimelinePanelInteractionSupport.swift"
            ),
            encoding: .utf8
        )

        #expect(source.contains("longPressStartWindowX"))
        #expect(source.contains("stableLongPressCurrentX("))
        #expect(source.contains("recognizer.location(in: recognizer.view?.window).x"))
        #expect(!source.contains("onLongPressChanged?(longPressStartX, location.x)"))
        #expect(!source.contains("onLongPressEnded?(longPressStartX, location.x)"))
    }
}
