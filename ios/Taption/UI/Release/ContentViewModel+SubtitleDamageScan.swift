import Foundation

extension ContentViewModel {
    /// Owner directive 2026-07-29: a project saved before the frame-143 fix
    /// (`48a97fca1`) can carry subtitle rows the old coordinate-space flip
    /// collapsed. Detect them when the project opens and OFFER a repair.
    /// Nothing here ever changes the document on its own.

    static func subtitleDamageProjectKey(
        url: URL?,
        subtitles: [SubtitleSegment]
    ) -> String {
        if let url {
            return "url:\(url.standardizedFileURL.path)"
        }
        return "fingerprint:\(timelineSourceFingerprint(for: subtitles))"
    }

    /// Queues the scan for the run loop turn AFTER the open finishes, so the
    /// measured project-open path carries none of this work and the offer lands
    /// on an already-interactive editor.
    func scheduleSubtitleDamageScanAfterProjectOpen(context: String) {
        let projectKey = Self.subtitleDamageProjectKey(
            url: loadedAISSProjectURL,
            subtitles: subtitles
        )
        subtitleDamageRepairPrompt = nil
        guard !declinedSubtitleDamageProjectKeys.contains(projectKey) else { return }
        Task { @MainActor [weak self] in
            self?.runSubtitleDamageScanAfterProjectOpen(
                projectKey: projectKey,
                context: context
            )
        }
    }

    func runSubtitleDamageScanAfterProjectOpen(projectKey: String, context: String) {
        // Identity guard: another project (or a media swap) may have landed
        // between the open and this turn.
        let currentKey = Self.subtitleDamageProjectKey(
            url: loadedAISSProjectURL,
            subtitles: subtitles
        )
        guard currentKey == projectKey,
              !declinedSubtitleDamageProjectKeys.contains(projectKey) else { return }
        // Fail-closed: without a proven timeline fps the frame math would be
        // guesswork, so no scan runs at all.
        guard let fps = quantizationCorrectionFPS else {
            logAutomation(
                "subtitle_damage_scan",
                fields: [
                    "context": .string(context),
                    "segment_count": .int(subtitles.count),
                    "status": .string("skipped"),
                    "reason": .string("timeline_fps_unknown")
                ]
            )
            return
        }

        let startedUptime = ProcessInfo.processInfo.systemUptime
        let report = SubtitleDamageScanPolicy.scan(segments: subtitles, fps: fps)
        let elapsedMilliseconds = (ProcessInfo.processInfo.systemUptime - startedUptime) * 1_000

        logAutomation(
            "subtitle_damage_scan",
            fields: subtitleDamageScanFields(
                report: report,
                context: context,
                extra: [
                    "elapsed_ms": .double((elapsedMilliseconds * 1_000).rounded() / 1_000),
                    "status": .string(report.isEmpty ? "clean" : "damage_found")
                ]
            )
        )

        guard !report.isEmpty else {
            subtitleDamageRepairPrompt = nil
            return
        }
        guard !report.repairableFindings.isEmpty else {
            // Detected but unproven. Never offer a batch the engine cannot
            // justify; the status line still tells the owner to look.
            subtitleDamageRepairPrompt = nil
            statusMessage = AppUIStrings.subtitleDamageManualReviewOnlyMessage
            return
        }
        subtitleDamageRepairPrompt = SubtitleDamageRepairPromptState(
            projectKey: projectKey,
            report: report
        )
    }

    /// `[Repair]` — one batch adjustment, one undo entry.
    ///
    /// The prompt travels in as a value (SwiftUI's `presenting:` payload) so
    /// the decision never races the alert's own dismissal write.
    func confirmSubtitleDamageRepair(_ prompt: SubtitleDamageRepairPromptState) {
        subtitleDamageRepairPrompt = nil
        let report = prompt.report
        let plan = SubtitleDamageScanPolicy.repairPlan(for: report)
        guard !plan.isEmpty else {
            logSubtitleDamageRepairSkipped(report: report, reason: "empty_plan")
            return
        }

        let before = subtitles
        let repaired = SubtitleDamageScanPolicy.applyingRepair(plan, to: before)
        guard repaired != before else {
            logSubtitleDamageRepairSkipped(report: report, reason: "no_change")
            return
        }

        // Fail-closed acceptance gate. A repair that loses a row, edits any
        // editable content, or leaves invalid timing is refused outright.
        let originalByID = Dictionary(before.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let preservesEditableContent = repaired.count == before.count
            && repaired.allSatisfy { segment in
                guard let original = originalByID[segment.id] else { return false }
                return segment.text == original.text
                    && segment.speaker == original.speaker
                    && segment.speakerLineAssignments == original.speakerLineAssignments
                    && segment.isGap == original.isGap
                    && segment.source == original.source
            }
        let hasValidTiming = repaired.allSatisfy { segment in
            guard segment.start.isFinite, segment.end.isFinite, segment.start >= 0 else { return false }
            return segment.isGap ? segment.end >= segment.start : segment.end > segment.start
        }
        let afterReport = SubtitleDamageScanPolicy.scan(
            segments: repaired,
            fps: report.fps
        )
        let improves = afterReport.findings.count < report.findings.count
            && afterReport.findingCount(of: .excessiveOverlap)
                <= report.findingCount(of: .excessiveOverlap)
        guard preservesEditableContent, hasValidTiming, improves else {
            logSubtitleDamageRepairSkipped(
                report: report,
                reason: !preservesEditableContent
                    ? "content_not_preserved"
                    : (hasValidTiming ? "no_improvement" : "invalid_timing"),
                extra: ["finding_count_after": .int(afterReport.findings.count)]
            )
            return
        }

        subtitles = repaired
        timelineCache = nil
        registerSubtitleEdit(before: before)
        statusMessage = AppUIStrings.subtitleDamageRepairAppliedMessage
        logAutomation(
            "subtitle_damage_repair_applied",
            fields: subtitleDamageScanFields(
                report: report,
                context: "project_open_prompt",
                extra: [
                    "adjusted_segment_count": .int(plan.adjustments.count),
                    "moved_segment_count": .int(plan.movedSegmentCount),
                    "reordered": .bool(plan.reordersByStartFrame),
                    "finding_count_after": .int(afterReport.findings.count),
                    "status": .string("ok")
                ]
            )
        )
    }

    /// `[Later]` — never ask again for this project during this session.
    func declineSubtitleDamageRepair(_ prompt: SubtitleDamageRepairPromptState) {
        subtitleDamageRepairPrompt = nil
        declinedSubtitleDamageProjectKeys.insert(prompt.projectKey)
        logAutomation(
            "subtitle_damage_repair_declined",
            fields: subtitleDamageScanFields(
                report: prompt.report,
                context: "project_open_prompt",
                extra: ["status": .string("declined")]
            )
        )
    }

    private func logSubtitleDamageRepairSkipped(
        report: SubtitleDamageScanPolicy.Report,
        reason: String,
        extra: [String: AutomationLogValue] = [:]
    ) {
        var fields = extra
        fields["reason"] = .string(reason)
        fields["status"] = .string("skipped")
        logAutomation(
            "subtitle_damage_repair_applied",
            fields: subtitleDamageScanFields(
                report: report,
                context: "project_open_prompt",
                extra: fields
            )
        )
    }

    private func subtitleDamageScanFields(
        report: SubtitleDamageScanPolicy.Report,
        context: String,
        extra: [String: AutomationLogValue]
    ) -> [String: AutomationLogValue] {
        var fields: [String: AutomationLogValue] = [
            "context": .string(context),
            "segment_count": .int(subtitles.count),
            "fps": .double(report.fps),
            "finding_count": .int(report.findings.count),
            "repairable_count": .int(report.repairableFindings.count),
            "manual_review_count": .int(report.manualReviewFindings.count),
            "ratio_gate_withdrew_proposals": .bool(
                report.withdrewProposalsForImplausibleDamageRatio
            ),
            "reorders_by_start_frame": .bool(report.reordersByStartFrame)
        ]
        for kind in SubtitleDamageScanPolicy.DamageKind.allCases {
            fields["kind_\(kind.rawValue)"] = .int(report.findingCount(of: kind))
        }
        fields.merge(extra) { _, new in new }
        return fields
    }
}
