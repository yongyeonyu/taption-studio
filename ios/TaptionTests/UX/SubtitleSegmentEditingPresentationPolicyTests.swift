import Testing
import SwiftUI
import UIKit

@testable import Taption

struct SubtitleSegmentEditingPresentationPolicyTests {
    @Test func editorTextKeepsNormalLeadingAlignmentWhileEditing() {
        #expect(
            SubtitleSegmentEditingPresentationPolicy.editorTextAlignment(isEditing: true) == .left
        )
        #expect(
            SubtitleSegmentEditingPresentationPolicy.editorTextAlignment(isEditing: false) == .left
        )
        #expect(
            SubtitleSegmentEditingPresentationPolicy.editorFrameAlignment(isEditing: true) == .leading
        )
        #expect(
            SubtitleSegmentEditingPresentationPolicy.editorFrameAlignment(isEditing: false) == .leading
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

    @Test func boundaryHandleLifecycleResetDiagnosticsLogOnlyStatefulResets() {
        // No interaction state -> never log, playing or paused. The old
        // `|| !isPlaying` branch logged every paused reset, and render-window
        // shifts fire `.onDisappear` resets per handle, so an edit-mode
        // (always paused) trackpad drag produced 1,200 synchronous-flush
        // logs/sec (01.00.71 owner log) — main-thread freeze + crash.
        #expect(
            BoundaryHandleLifecycleDiagnosticsPolicy.shouldLogReset(
                isPlaying: true,
                hadInteractionState: false
            ) == false
        )
        #expect(
            BoundaryHandleLifecycleDiagnosticsPolicy.shouldLogReset(
                isPlaying: false,
                hadInteractionState: false
            ) == false
        )
        // Real interaction state still logs its reset, playing or paused.
        #expect(
            BoundaryHandleLifecycleDiagnosticsPolicy.shouldLogReset(
                isPlaying: true,
                hadInteractionState: true
            )
        )
        #expect(
            BoundaryHandleLifecycleDiagnosticsPolicy.shouldLogReset(
                isPlaying: false,
                hadInteractionState: true
            )
        )
    }
}
