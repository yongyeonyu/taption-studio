import Foundation

/// The one-shot, project-scoped repair OFFER produced after a project opens.
///
/// Presenting this state never changes the document. Only an explicit
/// `[Repair]` tap applies `SubtitleDamageScanPolicy.repairPlan(for:)`, and only
/// to the findings that carry a proven proposal.
struct SubtitleDamageRepairPromptState: Equatable, Sendable, Identifiable {
    let id: UUID
    /// Identifies the opened project so a decline suppresses this prompt for
    /// that project for the rest of the session.
    let projectKey: String
    let report: SubtitleDamageScanPolicy.Report

    init(
        id: UUID = UUID(),
        projectKey: String,
        report: SubtitleDamageScanPolicy.Report
    ) {
        self.id = id
        self.projectKey = projectKey
        self.report = report
    }

    var damagedSegmentCount: Int { report.findings.count }
    var repairableSegmentCount: Int { report.repairableFindings.count }
    /// 수동 확인 필요 — detected, never auto-adjusted.
    var manualReviewSegmentCount: Int { report.manualReviewFindings.count }

    var accessibilityValue: String {
        "damaged \(damagedSegmentCount) repairable \(repairableSegmentCount) manual \(manualReviewSegmentCount)"
    }
}
