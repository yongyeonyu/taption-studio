import Testing
import UIKit

@testable import Taption

struct SubtitleSegmentEditingPresentationPolicyTests {
    @Test func editorTextCentersOnlyWhileEditing() {
        #expect(
            SubtitleSegmentEditingPresentationPolicy.editorTextAlignment(isEditing: true) == .center
        )
        #expect(
            SubtitleSegmentEditingPresentationPolicy.editorTextAlignment(isEditing: false) == .left
        )
    }

    @Test func boundaryArrowsHideOnlyWhileEditingForSubtitleSegments() {
        #expect(
            SubtitleSegmentEditingPresentationPolicy.showsBoundaryArrows(
                arrowsVisible: true,
                isEditing: false,
                isGap: false
            )
        )
        #expect(
            SubtitleSegmentEditingPresentationPolicy.showsBoundaryArrows(
                arrowsVisible: true,
                isEditing: true,
                isGap: false
            ) == false
        )
        #expect(
            SubtitleSegmentEditingPresentationPolicy.showsBoundaryArrows(
                arrowsVisible: true,
                isEditing: true,
                isGap: false,
                allowsEditingBoundaryControls: true
            )
        )
        #expect(
            SubtitleSegmentEditingPresentationPolicy.showsBoundaryArrows(
                arrowsVisible: false,
                isEditing: false,
                isGap: false
            ) == false
        )
    }

    @Test func gapSegmentsDoNotSupportDirectBoundaryEditingOrArrows() {
        #expect(
            SubtitleSegmentEditingPresentationPolicy.supportsDirectBoundaryEditing(isGap: false)
        )
        #expect(
            SubtitleSegmentEditingPresentationPolicy.supportsDirectBoundaryEditing(isGap: true) == false
        )
        #expect(
            SubtitleSegmentEditingPresentationPolicy.supportsDirectBoundaryEditing(
                isGap: true,
                isEditing: true,
                allowsEditingBoundaryControls: true
            ) == false
        )
        #expect(
            SubtitleSegmentEditingPresentationPolicy.showsBoundaryArrows(
                arrowsVisible: true,
                isEditing: false,
                isGap: true
            ) == false
        )
    }

    @Test func boundaryHandleLifecycleResetDiagnosticsSkipInactivePlaybackResets() {
        #expect(
            BoundaryHandleLifecycleDiagnosticsPolicy.shouldLogReset(
                isPlaying: true,
                hadInteractionState: false
            ) == false
        )
        #expect(
            BoundaryHandleLifecycleDiagnosticsPolicy.shouldLogReset(
                isPlaying: true,
                hadInteractionState: true
            )
        )
        #expect(
            BoundaryHandleLifecycleDiagnosticsPolicy.shouldLogReset(
                isPlaying: false,
                hadInteractionState: false
            )
        )
    }
}
