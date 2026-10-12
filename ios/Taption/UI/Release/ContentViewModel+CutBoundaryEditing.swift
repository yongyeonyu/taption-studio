import Foundation

extension ContentViewModel {
    @discardableResult
    func adjustCutBoundary(fromFrame: Int, toFrame: Int) -> Bool {
        let startedAt = ProcessInfo.processInfo.systemUptime
        let totalFrames = resolvedCutBoundaryEditingTotalFrames()
        let sourceFrame = FrameClockSync.clampedFrame(fromFrame, totalFrames: totalFrames)
        let targetFrame = FrameClockSync.clampedFrame(toFrame, totalFrames: totalFrames)
        guard let movingCandidate = timelineCutBoundaryCandidates.candidates.first(where: { $0.frame == sourceFrame }) else {
            logCutBoundaryEditIgnored(
                "cut_boundary_handle_drag_committed",
                sourceFrame: sourceFrame,
                targetFrame: targetFrame,
                kind: nil,
                reason: "missing_source_boundary",
                startedAt: startedAt
            )
            return false
        }
        guard sourceFrame != targetFrame else {
            logCutBoundaryEditIgnored(
                "cut_boundary_handle_drag_committed",
                sourceFrame: sourceFrame,
                targetFrame: targetFrame,
                kind: movingCandidate.kind,
                reason: "unchanged_frame",
                startedAt: startedAt
            )
            return false
        }

        let remainingCandidates = timelineCutBoundaryCandidates.candidates.filter { candidate in
            !(candidate.frame == sourceFrame && candidate.kind == movingCandidate.kind)
        }
        let remainingStore = TimelineCutBoundaryCandidateStore(
            candidates: remainingCandidates,
            totalFrames: totalFrames
        )
        guard TimelineRulerCutBoundaryHandlePolicy.canAddBoundary(
            atFrame: targetFrame,
            in: remainingStore,
            totalFrames: totalFrames
        ) else {
            logCutBoundaryNoOverwrite(frame: targetFrame)
            logCutBoundaryEditIgnored(
                "cut_boundary_handle_drag_committed",
                sourceFrame: sourceFrame,
                targetFrame: targetFrame,
                kind: movingCandidate.kind,
                reason: "blocked_by_exact_boundary",
                startedAt: startedAt
            )
            return false
        }

        timelineCutBoundaryCandidates = TimelineCutBoundaryCandidateStore(
            candidates: remainingCandidates + [
                TimelineCutBoundaryCandidate(
                    frame: targetFrame,
                    kind: movingCandidate.kind,
                    origin: movingCandidate.origin
                )
            ],
            totalFrames: totalFrames
        )
        refreshCutBoundaryUnsavedChanges()
        logAutomation(
            "cut_boundary_handle_drag_committed",
            fields: cutBoundaryEditFields(
                sourceFrame: sourceFrame,
                targetFrame: targetFrame,
                kind: movingCandidate.kind,
                status: "ok",
                refused: false,
                reason: "ok",
                startedAt: startedAt
            )
        )
        return true
    }

    @discardableResult
    func addManualCutBoundary(atFrame frame: Int) -> Bool {
        let startedAt = ProcessInfo.processInfo.systemUptime
        let totalFrames = resolvedCutBoundaryEditingTotalFrames()
        let clampedFrame = FrameClockSync.clampedFrame(frame, totalFrames: totalFrames)
        guard TimelineRulerCutBoundaryHandlePolicy.canAddBoundary(
            atFrame: clampedFrame,
            in: timelineCutBoundaryCandidates,
            totalFrames: totalFrames
        ) else {
            logCutBoundaryNoOverwrite(frame: clampedFrame)
            logAutomation(
                "cut_boundary_manual_added",
                fields: cutBoundaryEditFields(
                    sourceFrame: clampedFrame,
                    targetFrame: clampedFrame,
                    kind: .exact,
                    status: "refused",
                    refused: true,
                    reason: "blocked_by_exact_boundary",
                    startedAt: startedAt
                )
            )
            return false
        }

        timelineCutBoundaryCandidates = timelineCutBoundaryCandidates.merging(
            [TimelineCutBoundaryCandidate(frame: clampedFrame, kind: .exact, origin: .manual)],
            totalFrames: totalFrames
        )
        refreshCutBoundaryUnsavedChanges()
        logAutomation(
            "cut_boundary_manual_added",
            fields: cutBoundaryEditFields(
                sourceFrame: clampedFrame,
                targetFrame: clampedFrame,
                kind: .exact,
                status: "ok",
                refused: false,
                reason: "ok",
                startedAt: startedAt
            )
        )
        return true
    }

    @discardableResult
    func deleteCutBoundary(atFrame frame: Int) -> Bool {
        let startedAt = ProcessInfo.processInfo.systemUptime
        let totalFrames = resolvedCutBoundaryEditingTotalFrames()
        let clampedFrame = FrameClockSync.clampedFrame(frame, totalFrames: totalFrames)
        guard let candidate = timelineCutBoundaryCandidates.candidates.first(where: { $0.frame == clampedFrame }) else {
            logCutBoundaryEditIgnored(
                "cut_boundary_manual_deleted",
                sourceFrame: clampedFrame,
                targetFrame: clampedFrame,
                kind: nil,
                reason: "missing_boundary",
                startedAt: startedAt
            )
            return false
        }
        guard TimelineRulerCutBoundaryHandlePolicy.canDelete(kind: candidate.kind) else {
            logAutomation(
                "cut_boundary_manual_deleted",
                fields: cutBoundaryEditFields(
                    sourceFrame: clampedFrame,
                    targetFrame: clampedFrame,
                    kind: candidate.kind,
                    status: "refused",
                    refused: true,
                    reason: "protected_exact",
                    startedAt: startedAt
                )
            )
            return false
        }

        timelineCutBoundaryCandidates = TimelineCutBoundaryCandidateStore(
            candidates: timelineCutBoundaryCandidates.candidates.filter { candidate in
                !(candidate.frame == clampedFrame && candidate.kind == .detected)
            },
            totalFrames: totalFrames
        )
        refreshCutBoundaryUnsavedChanges()
        logAutomation(
            "cut_boundary_manual_deleted",
            fields: cutBoundaryEditFields(
                sourceFrame: clampedFrame,
                targetFrame: clampedFrame,
                kind: candidate.kind,
                status: "ok",
                refused: false,
                reason: "ok",
                startedAt: startedAt
            )
        )
        return true
    }

    private func resolvedCutBoundaryEditingTotalFrames() -> Int {
        max(
            1,
            max(
                videoState.totalFrames,
                timelineCutBoundaryCandidates.totalFrames,
                timelineCutBoundaryCandidates.candidates.map(\.frame).max() ?? 0
            )
        )
    }

    private func logCutBoundaryNoOverwrite(frame: Int) {
        logAutomation(
            "cut_boundary_edit_no_overwrite",
            fields: [
                "frame": .int(frame),
                "blocked_by_exact_frame": .int(frame),
                "source_fps": .double(videoState.normalizedFPS)
            ]
        )
    }

    private func logCutBoundaryEditIgnored(
        _ event: String,
        sourceFrame: Int,
        targetFrame: Int,
        kind: TimelineCutBoundaryCandidate.Kind?,
        reason: String,
        startedAt: TimeInterval
    ) {
        logAutomation(
            event,
            fields: cutBoundaryEditFields(
                sourceFrame: sourceFrame,
                targetFrame: targetFrame,
                kind: kind,
                status: "ignored",
                refused: true,
                reason: reason,
                startedAt: startedAt
            )
        )
    }

    private func cutBoundaryEditFields(
        sourceFrame: Int,
        targetFrame: Int,
        kind: TimelineCutBoundaryCandidate.Kind?,
        status: String,
        refused: Bool,
        reason: String,
        startedAt: TimeInterval
    ) -> [String: AutomationLogValue] {
        [
            "from_frame": .int(sourceFrame),
            "to_frame": .int(targetFrame),
            "frame": .int(targetFrame),
            "kind": .string(kind?.rawValue ?? "none"),
            "source_fps": .double(videoState.normalizedFPS),
            "total_frames": .int(resolvedCutBoundaryEditingTotalFrames()),
            "status": .string(status),
            "refused": .bool(refused),
            "reason": .string(reason),
            "operation_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: startedAt)),
            "cut_boundary_edit_elapsed_ms": .int(nleMulticlipOperationElapsedMilliseconds(since: startedAt))
        ]
    }
}
