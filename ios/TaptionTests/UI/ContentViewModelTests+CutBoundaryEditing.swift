import CoreGraphics
import Foundation
import Testing
@testable import Taption

@MainActor
extension ContentViewModelTests {
    @Test func rulerCutBoundaryAddDeleteAndExactProtectionUpdateStoreAndLog() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 24,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "cut-boundary-editing.mov"
        )
        model.resetSubtitleSaveBaseline()
        model.timelineCutBoundaryCandidates = TimelineCutBoundaryCandidateStore(
            candidates: [TimelineCutBoundaryCandidate(frame: 60, kind: .detected)],
            totalFrames: 120
        )

        #expect(model.addManualCutBoundary(atFrame: 45))
        #expect(model.timelineCutBoundaryCandidates.nearestCandidate(to: 45, maximumDistance: 0)?.kind == .exact)
        #expect(model.hasUnsavedCutBoundaryChanges)
        #expect(recorder.events.contains { event, fields in
            event == "cut_boundary_manual_added"
                && fields["frame"] == .int(45)
                && fields["kind"] == .string("cut_exact")
                && fields["source_fps"] == .double(24)
                && fields["status"] == .string("ok")
        })

        #expect(model.deleteCutBoundary(atFrame: 60))
        #expect(model.timelineCutBoundaryCandidates.nearestCandidate(to: 60, maximumDistance: 0) == nil)
        #expect(recorder.events.contains { event, fields in
            event == "cut_boundary_manual_deleted"
                && fields["frame"] == .int(60)
                && fields["kind"] == .string("cut_detected")
                && fields["refused"] == .bool(false)
        })

        #expect(model.deleteCutBoundary(atFrame: 45) == false)
        #expect(model.timelineCutBoundaryCandidates.nearestCandidate(to: 45, maximumDistance: 0)?.kind == .exact)
        #expect(recorder.events.contains { event, fields in
            event == "cut_boundary_manual_deleted"
                && fields["frame"] == .int(45)
                && fields["kind"] == .string("cut_exact")
                && fields["refused"] == .bool(true)
                && fields["reason"] == .string("protected_exact")
        })
    }

    @Test func rulerCutBoundaryDragPreservesKindAndRefusesExactOverwrite() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 2,
            currentFrame: 0,
            totalFrames: 120,
            fps: 60,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "cut-boundary-drag.mov"
        )
        model.resetSubtitleSaveBaseline()
        model.timelineCutBoundaryCandidates = TimelineCutBoundaryCandidateStore(
            candidates: [
                TimelineCutBoundaryCandidate(frame: 30, kind: .exact),
                TimelineCutBoundaryCandidate(frame: 60, kind: .detected)
            ],
            totalFrames: 120
        )

        #expect(model.adjustCutBoundary(fromFrame: 60, toFrame: 75))
        #expect(model.timelineCutBoundaryCandidates.nearestCandidate(to: 60, maximumDistance: 0) == nil)
        #expect(model.timelineCutBoundaryCandidates.nearestCandidate(to: 75, maximumDistance: 0)?.kind == .detected)
        #expect(recorder.events.contains { event, fields in
            event == "cut_boundary_handle_drag_committed"
                && fields["from_frame"] == .int(60)
                && fields["to_frame"] == .int(75)
                && fields["kind"] == .string("cut_detected")
                && fields["source_fps"] == .double(60)
                && fields["status"] == .string("ok")
        })

        #expect(model.adjustCutBoundary(fromFrame: 75, toFrame: 30) == false)
        #expect(model.timelineCutBoundaryCandidates.nearestCandidate(to: 75, maximumDistance: 0)?.kind == .detected)
        #expect(model.timelineCutBoundaryCandidates.nearestCandidate(to: 30, maximumDistance: 0)?.kind == .exact)
        #expect(recorder.events.contains { event, fields in
            event == "cut_boundary_edit_no_overwrite"
                && fields["frame"] == .int(30)
                && fields["blocked_by_exact_frame"] == .int(30)
                && fields["source_fps"] == .double(60)
        })
    }

    @Test func rulerCutBoundaryEditingDefaultsOnAfterOwnerApproval() {
        // Owner approved the ruler triangle-handle editing UI (2026-07-10); the
        // env var remains a force-off escape hatch.
        #expect(TimelineRulerCutBoundaryEditingPolicy.defaultIsEnabled == true)
        if getenv("AISS_TIMELINE_RULER_CUT_BOUNDARY_EDITING") == nil {
            #expect(TimelineRulerCutBoundaryEditingPolicy.isEnabled == true)
        }
    }
}
