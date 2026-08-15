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

    @Test func appGestureAdapterForwardsThePackagedContract() throws {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let source = try String(
            contentsOf: testFileURL
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent(
                    "Taption/UX/Release/SubtitleSegmentLongPressMergeGesturePolicy.swift"
                ),
            encoding: .utf8
        )
        #expect(!source.contains("import TaptionCoreEngine"))
        #expect(source.contains("SubtitleSegmentInteractionEngineAdapter"))
        let adapter = try String(
            contentsOf: testFileURL
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent(
                    "Taption/Core/Engine/Policy/SubtitleSegmentInteractionEngineAdapter.swift"
                ),
            encoding: .utf8
        )
        #expect(adapter.contains("PackagedSubtitleSegmentLongPressPolicy"))
        #expect(adapter.contains("PackagedSubtitleBoundaryArrowLongPressState"))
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

    @Test func boundaryArrowHoldPromotesAtTheSharedBodyThreshold() {
        var routing = SubtitleBoundaryArrowLongPressRoutingState()
        routing.begin(allowsReorder: true)

        #expect(routing.route == .boundaryTrim)
        #expect(routing.isPromotionArmed)
        routing.observePreactivationTravel(
            CGSize(width: 12, height: 12)
        )
        let promoted = routing.promoteIfArmed()
        #expect(promoted)
        #expect(routing.route == .reorder)
        let completedRoute = routing.end()
        #expect(completedRoute == .reorder)
        #expect(routing.route == .idle)
    }

    @Test func boundaryArrowMovementBeforeTheHoldThresholdRemainsTrim() {
        var routing = SubtitleBoundaryArrowLongPressRoutingState()
        routing.begin(allowsReorder: true)
        routing.observePreactivationTravel(
            CGSize(
                width: SubtitleSegmentLongPressMergeGesturePolicy
                    .maximumTouchTravel + 0.1,
                height: 0
            )
        )

        #expect(!routing.isPromotionArmed)
        let promoted = routing.promoteIfArmed()
        #expect(!promoted)
        let completedRoute = routing.end()
        #expect(completedRoute == .boundaryTrim)
    }

    @Test func bothBoundaryArrowsHaveDistinctReorderInputRoutes() {
        #expect(
            SubtitleBoundaryArrowLongPressRoutingState.inputRoute(for: .start)
                == "boundary_arrow_start"
        )
        #expect(
            SubtitleBoundaryArrowLongPressRoutingState.inputRoute(for: .end)
                == "boundary_arrow_end"
        )
    }

    @Test func bothBoundaryArrowSurfacesWireTheSameReorderLifecycle() throws {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let iosRoot = testFileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let handleSource = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/TimelineDiamondHandleView.swift"
            ),
            encoding: .utf8
        )
        let trackSource = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/SubtitleFrameTrackView.swift"
            ),
            encoding: .utf8
        )

        #expect(handleSource.contains("beginLongPressRoutingIfNeeded"))
        #expect(
            handleSource.contains(
                "onLongPressReorderChanged(value.translation.width)"
            )
        )
        #expect(trackSource.contains(".inputRoute(for: .start)"))
        #expect(trackSource.contains(".inputRoute(for: .end)"))
        #expect(
            trackSource.components(
                separatedBy: "onLongPressReorderBegan:"
            ).count - 1 == 2
        )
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
