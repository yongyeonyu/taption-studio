import Foundation

/// One-shot, pure scan that looks for subtitle rows a PREVIOUS build could have
/// written incorrectly, so project open can OFFER a repair instead of silently
/// changing the owner's document.
///
/// Why this exists
/// ---------------
/// The frame-143 coordinate-space flip (root cause fixed in `48a97fca1`, see
/// `SubtitleBoundaryDragCoordinateContinuityPolicy`) committed a boundary drag
/// against the viewport instead of the timeline content. On the owner's device a
/// subtitle whose end lived near frame 47,150 was committed at frame 143; because
/// `end < start`, the model's minimum-duration clamp rewrote the row to
/// `start + 0.1 s` — six frames at 60 fps — and left a ~195 frame hole where the
/// caption used to be. Projects saved before the fix can still carry those rows.
///
/// What this is NOT
/// ----------------
/// This is not a document invariant checker and it never mutates anything. It
/// only produces evidence. `1 frame` is a perfectly legal subtitle length and the
/// owner intentionally authors ultra-short (0.1 s) cues, so a short duration on
/// its own is NEVER damage. Every rule below is deliberately biased toward
/// silence: an unproven case is reported as `수동 확인 필요` (no proposal) and is
/// excluded from the batch repair, exactly like the fail-closed release path in
/// `SubtitleBoundaryDragCoordinateContinuityPolicy.committedFrame`.
///
/// Pure/nonisolated: no SwiftUI, no view-model state, no I/O, no clocks.
nonisolated enum SubtitleDamageScanPolicy {

    // MARK: - Kinds

    enum DamageKind: String, Equatable, Sendable, CaseIterable {
        /// Collapsed onto the minimum-duration clamp AND leaving an abnormal
        /// hole on exactly one side (the frame-143 signature).
        case collapsedWithHole = "collapsed_with_hole"
        /// `end <= start`, or a non-finite boundary (legacy/older data).
        case invertedBoundary = "inverted_boundary"
        /// Overlaps its timeline neighbour past the existing frame-grid
        /// allowance (sub-frame quantization overlap is legal, whole frames are
        /// not).
        case excessiveOverlap = "excessive_overlap"
        /// The stored array order disagrees with start-frame order.
        case startOrderInversion = "start_order_inversion"
    }

    // MARK: - Findings

    struct Proposal: Equatable, Sendable {
        let startFrame: Int
        let endFrame: Int
    }

    struct Finding: Equatable, Sendable, Identifiable {
        /// The damaged segment's stable id.
        let id: UUID
        /// The row's display index at scan time (for the operator-facing list).
        let displayIndex: Int
        let kind: DamageKind
        let currentStartFrame: Int
        let currentEndFrame: Int
        /// `nil` == 수동 확인 필요: detected, but no restoration can be proven
        /// from neighbour geometry. Never included in the batch repair.
        let proposal: Proposal?

        var requiresManualReview: Bool { proposal == nil }

        /// True when the proposal would actually move a boundary. A pure
        /// `startOrderInversion` proposal keeps both frames and is repaired by
        /// the array reorder instead.
        var proposalMovesBoundary: Bool {
            guard let proposal else { return false }
            return proposal.startFrame != currentStartFrame
                || proposal.endFrame != currentEndFrame
        }
    }

    struct Report: Equatable, Sendable {
        let findings: [Finding]
        /// True when the stored array order must be re-sorted by start frame.
        let reordersByStartFrame: Bool
        /// Frames-per-second the scan reasoned in (already normalized).
        let fps: Double
        /// True when the scan distrusted its own model (too many rows flagged)
        /// and withdrew every proposal.
        let withdrewProposalsForImplausibleDamageRatio: Bool

        static let empty = Report(
            findings: [],
            reordersByStartFrame: false,
            fps: 0,
            withdrewProposalsForImplausibleDamageRatio: false
        )

        var isEmpty: Bool { findings.isEmpty }

        var repairableFindings: [Finding] {
            findings.filter { !$0.requiresManualReview }
        }

        var manualReviewFindings: [Finding] {
            findings.filter(\.requiresManualReview)
        }

        func findingCount(of kind: DamageKind) -> Int {
            findings.reduce(0) { $0 + ($1.kind == kind ? 1 : 0) }
        }
    }

    // MARK: - Policy constants

    /// The 0.1 s comfort clamp already used by every interactive trim
    /// (`SubtitleBoundaryAdjustment+SingleEdge`, `ContentViewModel`'s duration
    /// and split seams). A collapse lands exactly on it, so it is the only
    /// duration worth suspecting — and `1 frame` stays legal.
    static func comfortMinimumFrames(fps: Double) -> Int {
        max(1, FrameClockSync.frame(for: 0.1, fps: fps, mode: .ceil))
    }

    /// Absolute floor before a gap counts as a hole: half a second, and never
    /// less than five clamp lengths. Below this a gap is ordinary breathing
    /// room between captions.
    static func minimumAbnormalHoleFrames(fps: Double) -> Int {
        max(
            5 * comfortMinimumFrames(fps: fps),
            max(1, FrameClockSync.frame(for: 0.5, fps: fps, mode: .ceil))
        )
    }

    /// A hole must also exceed the document's own typical spacing by this
    /// factor. Stands in for "원래 간격" — the pre-damage gap is unknowable, so
    /// the document's own habit is the reference.
    static let abnormalHoleReferenceGapMultiplier: Double = 2

    /// The reference gap is capped at one second so a sparse (mostly silent)
    /// document cannot raise the bar high enough to hide real damage.
    static func referenceGapCapFrames(fps: Double) -> Int {
        max(1, FrameClockSync.frame(for: 1.0, fps: fps, mode: .ceil))
    }

    /// Characters-per-second no authored caption reaches. Korean packaging
    /// policies live near 9-12 CPS; 40 is several times any real limit, so a
    /// row above it cannot have been typed to fit its current duration — it was
    /// written long and then squashed. Used only to promote a detected row from
    /// 수동 확인 필요 to auto-repairable.
    static let implausibleCharactersPerSecond: Double = 40

    /// Rows shorter than this are ambiguous no matter how fast they read
    /// (an intentional "아!" marker), so they never earn a proposal.
    static let minimumImplausibleCharacterCount: Int = 4

    /// If more than this share of the document looks damaged, the model of
    /// "normal" is wrong, not the document. Every proposal is withdrawn.
    static let maximumRepairableFindingRatio: Double = 0.25

    /// Small documents still get a workable allowance.
    static let minimumRepairableFindingAllowance: Int = 3

    // MARK: - Scan

    /// Single ordered pass over an opened project's subtitle array.
    ///
    /// Fail-closed: a non-finite/absent frame rate, or an empty document,
    /// produces no findings at all.
    static func scan(segments: [SubtitleSegment], fps: Double) -> Report {
        guard fps.isFinite, fps > 0, !segments.isEmpty else { return .empty }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)

        let rows = segments.enumerated().map { offset, segment in
            Row(position: offset, segment: segment, fps: normalizedFPS)
        }

        // Timeline geometry is judged in start-frame order; the stored array
        // order is judged separately (rule d).
        let geometric = rows.sorted { lhs, rhs in
            if lhs.startFrame != rhs.startFrame { return lhs.startFrame < rhs.startFrame }
            if lhs.endFrame != rhs.endFrame { return lhs.endFrame < rhs.endFrame }
            return lhs.position < rhs.position
        }

        var findingsByID: [UUID: Finding] = [:]

        // (b) end <= start / non-finite.
        for (offset, row) in geometric.enumerated() where row.isInverted {
            let finding = invertedBoundaryFinding(
                row: row,
                previous: offset > 0 ? geometric[offset - 1] : nil,
                next: offset + 1 < geometric.count ? geometric[offset + 1] : nil
            )
            record(finding, into: &findingsByID)
        }

        // (c) whole-frame overlap with the next timeline neighbour.
        for offset in geometric.indices.dropLast() {
            let current = geometric[offset]
            let next = geometric[offset + 1]
            guard !current.isInverted, !next.isInverted else { continue }
            guard current.endFrame > next.startFrame else { continue }
            record(
                excessiveOverlapFinding(row: current, next: next),
                into: &findingsByID
            )
        }

        // (a) minimum-duration collapse that left an abnormal hole.
        let referenceGap = referenceGapFrames(in: geometric, fps: normalizedFPS)
        let holeThreshold = abnormalHoleThresholdFrames(
            referenceGapFrames: referenceGap,
            fps: normalizedFPS
        )
        for (offset, row) in geometric.enumerated() {
            guard let finding = collapsedWithHoleFinding(
                row: row,
                previous: offset > 0 ? geometric[offset - 1] : nil,
                next: offset + 1 < geometric.count ? geometric[offset + 1] : nil,
                holeThresholdFrames: holeThreshold,
                referenceGapFrames: referenceGap,
                fps: normalizedFPS
            ) else { continue }
            record(finding, into: &findingsByID)
        }

        // (d) stored order vs start-frame order.
        var reorders = false
        for offset in rows.indices.dropLast() where rows[offset].startFrame > rows[offset + 1].startFrame {
            reorders = true
            let row = rows[offset + 1]
            record(
                Finding(
                    id: row.segment.id,
                    displayIndex: row.segment.index,
                    kind: .startOrderInversion,
                    currentStartFrame: row.startFrame,
                    currentEndFrame: row.endFrame,
                    // Order is repaired by re-sorting; no boundary moves.
                    proposal: row.isInverted
                        ? nil
                        : Proposal(startFrame: row.startFrame, endFrame: row.endFrame)
                ),
                into: &findingsByID
            )
        }

        var findings = findingsByID.values.sorted { lhs, rhs in
            if lhs.currentStartFrame != rhs.currentStartFrame {
                return lhs.currentStartFrame < rhs.currentStartFrame
            }
            if lhs.currentEndFrame != rhs.currentEndFrame {
                return lhs.currentEndFrame < rhs.currentEndFrame
            }
            if lhs.displayIndex != rhs.displayIndex { return lhs.displayIndex < rhs.displayIndex }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        guard !findings.isEmpty else { return .empty }

        // Fail-closed sanity gate: a scan that believes a quarter of the
        // document is broken is describing its own bug, not the document.
        let allowance = max(
            minimumRepairableFindingAllowance,
            Int((Double(segments.count) * maximumRepairableFindingRatio).rounded(.up))
        )
        let repairableCount = findings.reduce(0) { $0 + ($1.requiresManualReview ? 0 : 1) }
        if repairableCount > allowance {
            findings = findings.map {
                Finding(
                    id: $0.id,
                    displayIndex: $0.displayIndex,
                    kind: $0.kind,
                    currentStartFrame: $0.currentStartFrame,
                    currentEndFrame: $0.currentEndFrame,
                    proposal: nil
                )
            }
            return Report(
                findings: findings,
                reordersByStartFrame: false,
                fps: normalizedFPS,
                withdrewProposalsForImplausibleDamageRatio: true
            )
        }

        return Report(
            findings: findings,
            reordersByStartFrame: reorders,
            fps: normalizedFPS,
            withdrewProposalsForImplausibleDamageRatio: false
        )
    }

    // MARK: - Repair plan

    struct RepairPlan: Equatable, Sendable {
        let adjustments: [UUID: Proposal]
        let reordersByStartFrame: Bool
        let fps: Double
        /// Rows whose boundaries actually move.
        let movedSegmentCount: Int

        var isEmpty: Bool { adjustments.isEmpty && !reordersByStartFrame }
    }

    /// The batch the owner would accept. Manual-review findings are excluded by
    /// construction.
    static func repairPlan(for report: Report) -> RepairPlan {
        var adjustments: [UUID: Proposal] = [:]
        var moved = 0
        for finding in report.findings {
            guard let proposal = finding.proposal else { continue }
            adjustments[finding.id] = proposal
            if finding.proposalMovesBoundary { moved += 1 }
        }
        let reorders = report.reordersByStartFrame
            && report.findings.contains { $0.kind == .startOrderInversion && !$0.requiresManualReview }
        return RepairPlan(
            adjustments: adjustments,
            reordersByStartFrame: reorders,
            fps: report.fps,
            movedSegmentCount: moved
        )
    }

    /// Pure applier. Frame-native (`updatingTiming(startFrame:endFrame:fps:)`),
    /// so every written boundary stays exactly on the canonical frame grid.
    /// Text, speaker, gap flag and source are never touched.
    static func applyingRepair(
        _ plan: RepairPlan,
        to segments: [SubtitleSegment]
    ) -> [SubtitleSegment] {
        guard !plan.isEmpty, plan.fps.isFinite, plan.fps > 0 else { return segments }
        let adjusted = segments.map { segment -> SubtitleSegment in
            guard let proposal = plan.adjustments[segment.id] else { return segment }
            let currentStart = FrameClockSync.frame(for: segment.start, fps: plan.fps, mode: .nearest)
            let currentEnd = FrameClockSync.frame(for: segment.end, fps: plan.fps, mode: .nearest)
            guard proposal.startFrame != currentStart || proposal.endFrame != currentEnd else {
                return segment
            }
            return segment.updatingTiming(
                startFrame: proposal.startFrame,
                endFrame: proposal.endFrame,
                fps: plan.fps
            )
        }
        guard plan.reordersByStartFrame else { return adjusted }
        return SubtitleTimelineRows.renumber(adjusted)
    }

    // MARK: - Rules

    private struct Row {
        let position: Int
        let segment: SubtitleSegment
        let startFrame: Int
        let endFrame: Int
        let hasFiniteBoundaries: Bool

        init(position: Int, segment: SubtitleSegment, fps: Double) {
            self.position = position
            self.segment = segment
            let finite = segment.start.isFinite && segment.end.isFinite
            hasFiniteBoundaries = finite
            startFrame = finite
                ? FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest)
                : 0
            endFrame = finite
                ? FrameClockSync.frame(for: segment.end, fps: fps, mode: .nearest)
                : 0
        }

        var durationFrames: Int { endFrame - startFrame }

        /// A silence row may legally be empty; a real caption may not.
        var isInverted: Bool {
            guard hasFiniteBoundaries else { return true }
            return segment.isGap ? endFrame < startFrame : endFrame <= startFrame
        }

        var minimumOwnFrames: Int { segment.isGap ? 0 : 1 }
    }

    /// Priority when one row trips several rules: the most structurally broken
    /// description wins, so a row carries exactly one proposal.
    private static func priority(of kind: DamageKind) -> Int {
        switch kind {
        case .invertedBoundary: return 0
        case .excessiveOverlap: return 1
        case .collapsedWithHole: return 2
        case .startOrderInversion: return 3
        }
    }

    private static func record(_ finding: Finding?, into store: inout [UUID: Finding]) {
        guard let finding else { return }
        guard let existing = store[finding.id] else {
            store[finding.id] = finding
            return
        }
        if priority(of: finding.kind) < priority(of: existing.kind) {
            store[finding.id] = finding
        }
    }

    private static func invertedBoundaryFinding(
        row: Row,
        previous: Row?,
        next: Row?
    ) -> Finding {
        let proposal: Proposal? = {
            guard row.hasFiniteBoundaries else { return nil }
            let lowerBound = previous.map(\.endFrame) ?? 0
            let upperBound = next?.startFrame
            if row.endFrame < row.startFrame {
                // Most plausible legacy cause is a transposed pair. Accept the
                // swap only when it lands inside the untouched neighbour window
                // without creating an overlap; otherwise nothing is proven.
                let swappedStart = row.endFrame
                let swappedEnd = row.startFrame
                guard swappedEnd - swappedStart >= max(1, row.minimumOwnFrames),
                      swappedStart >= lowerBound,
                      upperBound.map({ swappedEnd <= $0 }) ?? true else {
                    return nil
                }
                return Proposal(startFrame: swappedStart, endFrame: swappedEnd)
            }
            // Zero-length caption: the smallest legal repair is one frame, and
            // only when it does not touch the next row.
            let repairedEnd = row.startFrame + 1
            guard upperBound.map({ repairedEnd <= $0 }) ?? true else { return nil }
            return Proposal(startFrame: row.startFrame, endFrame: repairedEnd)
        }()
        return Finding(
            id: row.segment.id,
            displayIndex: row.segment.index,
            kind: .invertedBoundary,
            currentStartFrame: row.startFrame,
            currentEndFrame: row.endFrame,
            proposal: proposal
        )
    }

    private static func excessiveOverlapFinding(row: Row, next: Row) -> Finding {
        let trimmedEnd = next.startFrame
        let keepsMinimum = trimmedEnd - row.startFrame >= row.minimumOwnFrames
        return Finding(
            id: row.segment.id,
            displayIndex: row.segment.index,
            kind: .excessiveOverlap,
            currentStartFrame: row.startFrame,
            currentEndFrame: row.endFrame,
            proposal: keepsMinimum
                ? Proposal(startFrame: row.startFrame, endFrame: trimmedEnd)
                : nil
        )
    }

    private static func collapsedWithHoleFinding(
        row: Row,
        previous: Row?,
        next: Row?,
        holeThresholdFrames: Int,
        referenceGapFrames: Int,
        fps: Double
    ) -> Finding? {
        guard !row.segment.isGap, !row.isInverted else { return nil }
        let duration = row.durationFrames
        guard duration >= 1, duration <= comfortMinimumFrames(fps: fps) else { return nil }

        let holeBefore = previous.flatMap { previous -> Int? in
            let gap = row.startFrame - previous.endFrame
            return gap >= 0 ? gap : nil
        }
        let holeAfter = next.flatMap { next -> Int? in
            let gap = next.startFrame - row.endFrame
            return gap >= 0 ? gap : nil
        }
        let abnormalBefore = holeBefore.map { $0 >= holeThresholdFrames } ?? false
        let abnormalAfter = holeAfter.map { $0 >= holeThresholdFrames } ?? false
        guard abnormalBefore || abnormalAfter else { return nil }

        // Only a one-sided hole describes the frame-143 collapse: the untouched
        // side still shows the author's real spacing. Damage on both sides is
        // indistinguishable from an intentional short cue standing alone in
        // silence, so it stays 수동 확인 필요.
        let proposal: Proposal? = {
            guard abnormalBefore != abnormalAfter,
                  isImplausiblyFastToRead(row: row, fps: fps) else { return nil }
            if abnormalAfter {
                guard let next, let holeBefore else { return nil }
                let preservedGap = min(max(0, holeBefore), referenceGapFrames)
                let repairedEnd = next.startFrame - preservedGap
                guard repairedEnd - row.startFrame > duration else { return nil }
                return Proposal(startFrame: row.startFrame, endFrame: repairedEnd)
            }
            guard let previous, let holeAfter else { return nil }
            let preservedGap = min(max(0, holeAfter), referenceGapFrames)
            let repairedStart = previous.endFrame + preservedGap
            guard row.endFrame - repairedStart > duration, repairedStart >= 0 else { return nil }
            return Proposal(startFrame: repairedStart, endFrame: row.endFrame)
        }()

        return Finding(
            id: row.segment.id,
            displayIndex: row.segment.index,
            kind: .collapsedWithHole,
            currentStartFrame: row.startFrame,
            currentEndFrame: row.endFrame,
            proposal: proposal
        )
    }

    /// The squash signature: text that could never have been authored to fit
    /// the duration it currently occupies.
    private static func isImplausiblyFastToRead(row: Row, fps: Double) -> Bool {
        let characters = row.segment.text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .count
        guard characters >= minimumImplausibleCharacterCount else { return false }
        let seconds = FrameClockSync.time(for: row.durationFrames, fps: fps)
        guard seconds > 0 else { return false }
        return Double(characters) / seconds > implausibleCharactersPerSecond
    }

    /// Median positive gap between consecutive timeline rows — the document's
    /// own habit, capped so a sparse document cannot mask damage.
    private static func referenceGapFrames(in geometric: [Row], fps: Double) -> Int {
        guard geometric.count > 1 else { return 0 }
        var gaps: [Int] = []
        gaps.reserveCapacity(geometric.count - 1)
        for offset in geometric.indices.dropLast() {
            let gap = geometric[offset + 1].startFrame - geometric[offset].endFrame
            if gap > 0 { gaps.append(gap) }
        }
        guard !gaps.isEmpty else { return 0 }
        gaps.sort()
        let median = gaps[gaps.count / 2]
        return min(median, referenceGapCapFrames(fps: fps))
    }

    private static func abnormalHoleThresholdFrames(
        referenceGapFrames: Int,
        fps: Double
    ) -> Int {
        max(
            minimumAbnormalHoleFrames(fps: fps),
            Int((Double(referenceGapFrames) * abnormalHoleReferenceGapMultiplier).rounded(.up))
        )
    }
}
