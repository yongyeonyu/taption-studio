import Foundation
import Testing
@testable import Taption

/// Owner directive 2026-07-29: detect subtitle rows that a PRE-`48a97fca1`
/// build could have damaged (frame-143 coordinate-space flip) when a project
/// opens, and OFFER a repair. The device evidence is one caption whose end
/// boundary near frame 47,150 was committed at frame 143, collapsing the row to
/// the 0.1 s clamp (6 frames at 60 fps) and leaving a 195 frame hole.
///
/// The hard constraint pinned here is the FALSE POSITIVE side: 1-frame captions
/// are legal, the owner intentionally authors 0.1 s cues, and neither may ever
/// be proposed for adjustment.
struct SubtitleDamageScanPolicyTests {
    private static let fps: Double = 60

    private static func segment(
        _ index: Int,
        _ startFrame: Int,
        _ endFrame: Int,
        _ text: String,
        isGap: Bool = false,
        id: UUID? = nil
    ) -> SubtitleSegment {
        SubtitleSegment(
            id: id ?? UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", index))!,
            index: index,
            start: FrameClockSync.time(for: startFrame, fps: fps),
            end: FrameClockSync.time(for: endFrame, fps: fps),
            text: text,
            isGap: isGap
        )
    }

    private static func frames(_ segment: SubtitleSegment) -> (start: Int, end: Int) {
        (
            FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest),
            FrameClockSync.frame(for: segment.end, fps: fps, mode: .nearest)
        )
    }

    // MARK: - Policy constants

    @Test func clampConstantsMatchTheInteractiveTrimPolicy() {
        // The same 0.1 s comfort clamp the boundary drag uses.
        #expect(SubtitleDamageScanPolicy.comfortMinimumFrames(fps: 60) == 6)
        #expect(SubtitleDamageScanPolicy.comfortMinimumFrames(fps: 30) == 3)
        // A 1 fps timeline still keeps the hard one-frame floor.
        #expect(SubtitleDamageScanPolicy.comfortMinimumFrames(fps: 1) == 1)
        #expect(SubtitleDamageScanPolicy.minimumAbnormalHoleFrames(fps: 60) == 30)
    }

    // MARK: - False positives (the expensive failure)

    @Test func intentionalUltraShortCuesInNormalSpacingAreNotDamage() {
        let segments = [
            Self.segment(1, 0, 120, "안녕하세요"),
            // Owner's intentional 0.1 s cue.
            Self.segment(2, 126, 132, "아!"),
            // A single frame is legal by contract.
            Self.segment(3, 138, 139, "!"),
            Self.segment(4, 145, 265, "다음 자막입니다")
        ]
        let report = SubtitleDamageScanPolicy.scan(segments: segments, fps: Self.fps)
        #expect(report.isEmpty)
        #expect(report.findings.isEmpty)
    }

    @Test func shortCueStandingAloneInSilenceIsNeverAutoRepaired() {
        // Holes on BOTH sides are indistinguishable from a deliberate marker
        // dropped into a silent stretch, so no proposal may be produced.
        let segments = [
            Self.segment(1, 0, 120, "앞 자막"),
            Self.segment(2, 600, 606, "여기 짧은 자막입니다"),
            Self.segment(3, 1200, 1320, "뒷 자막")
        ]
        let report = SubtitleDamageScanPolicy.scan(segments: segments, fps: Self.fps)
        #expect(report.findings.count == 1)
        #expect(report.findings.first?.kind == .collapsedWithHole)
        #expect(report.findings.first?.requiresManualReview == true)
        #expect(report.repairableFindings.isEmpty)
        #expect(SubtitleDamageScanPolicy.repairPlan(for: report).isEmpty)
    }

    @Test func oneSidedHoleWithReadableShortTextStaysManualReview() {
        // Same geometry as the damaged case, but the text genuinely fits 0.1 s.
        let segments = [
            Self.segment(1, 0, 120, "앞"),
            Self.segment(2, 126, 132, "아!"),
            Self.segment(3, 327, 447, "뒤")
        ]
        let report = SubtitleDamageScanPolicy.scan(segments: segments, fps: Self.fps)
        #expect(report.findings.count == 1)
        #expect(report.findings.first?.kind == .collapsedWithHole)
        #expect(report.findings.first?.requiresManualReview == true)
    }

    @Test func unknownFrameRateProducesNoFindings() {
        let segments = [
            Self.segment(1, 0, 120, "앞 자막"),
            Self.segment(2, 126, 132, "손상된 것처럼 보이는 긴 자막 텍스트"),
            Self.segment(3, 327, 447, "뒷 자막")
        ]
        #expect(SubtitleDamageScanPolicy.scan(segments: segments, fps: 0).isEmpty)
        #expect(SubtitleDamageScanPolicy.scan(segments: segments, fps: .nan).isEmpty)
        #expect(SubtitleDamageScanPolicy.scan(segments: [], fps: Self.fps).isEmpty)
    }

    // MARK: - (a) The owner's frame-143 collapse

    @Test func frame143CollapseIsDetectedAndProposedFromNeighbourGeometry() {
        let segments = [
            Self.segment(1, 0, 120, "첫 번째 자막"),
            // 6 frames = the 0.1 s clamp; 22 characters could never be read here.
            Self.segment(2, 126, 132, "이렇게 그냥 강당 안에서 상영을 해주네요"),
            Self.segment(3, 327, 447, "다음 자막")
        ]
        let report = SubtitleDamageScanPolicy.scan(segments: segments, fps: Self.fps)
        #expect(report.findings.count == 1)
        let finding = try! #require(report.findings.first)
        #expect(finding.kind == .collapsedWithHole)
        #expect(finding.currentStartFrame == 126)
        #expect(finding.currentEndFrame == 132)
        #expect(finding.requiresManualReview == false)
        // Restored up to the neighbour boundary, keeping the 6-frame spacing the
        // untouched side of the row still proves.
        #expect(finding.proposal?.startFrame == 126)
        #expect(finding.proposal?.endFrame == 321)
        #expect(report.reordersByStartFrame == false)
    }

    @Test func repairRestoresTheCollapsedRowAndRescansClean() {
        let segments = [
            Self.segment(1, 0, 120, "첫 번째 자막"),
            Self.segment(2, 126, 132, "이렇게 그냥 강당 안에서 상영을 해주네요"),
            Self.segment(3, 327, 447, "다음 자막")
        ]
        let report = SubtitleDamageScanPolicy.scan(segments: segments, fps: Self.fps)
        let plan = SubtitleDamageScanPolicy.repairPlan(for: report)
        #expect(plan.adjustments.count == 1)
        #expect(plan.movedSegmentCount == 1)
        #expect(plan.reordersByStartFrame == false)

        let repaired = SubtitleDamageScanPolicy.applyingRepair(plan, to: segments)
        #expect(repaired.count == segments.count)
        #expect(Self.frames(repaired[1]) == (126, 321))
        // Untouched rows stay byte-identical.
        #expect(repaired[0] == segments[0])
        #expect(repaired[2] == segments[2])
        // Text/speaker/order/id are never rewritten.
        #expect(repaired[1].text == segments[1].text)
        #expect(repaired[1].id == segments[1].id)
        #expect(repaired[1].index == segments[1].index)
        // Boundaries land exactly on the canonical frame grid.
        #expect(repaired[1].start == FrameClockSync.time(for: 126, fps: Self.fps))
        #expect(repaired[1].end == FrameClockSync.time(for: 321, fps: Self.fps))
        // And the repair actually clears the finding.
        #expect(SubtitleDamageScanPolicy.scan(segments: repaired, fps: Self.fps).isEmpty)
    }

    // MARK: - (b) end < start

    @Test func transposedBoundaryIsProposedOnlyWhenItFitsTheNeighbourWindow() {
        let fits = [
            Self.segment(1, 0, 60, "앞"),
            Self.segment(2, 200, 100, "뒤집힌 자막"),
            Self.segment(3, 300, 360, "뒤")
        ]
        let report = SubtitleDamageScanPolicy.scan(segments: fits, fps: Self.fps)
        let finding = try! #require(report.findings.first { $0.kind == .invertedBoundary })
        #expect(finding.proposal?.startFrame == 100)
        #expect(finding.proposal?.endFrame == 200)

        let blocked = [
            // The previous row already occupies the swapped span.
            Self.segment(1, 0, 150, "앞"),
            Self.segment(2, 200, 100, "뒤집힌 자막"),
            Self.segment(3, 300, 360, "뒤")
        ]
        let blockedReport = SubtitleDamageScanPolicy.scan(segments: blocked, fps: Self.fps)
        let blockedFinding = try! #require(
            blockedReport.findings.first { $0.kind == .invertedBoundary }
        )
        #expect(blockedFinding.requiresManualReview)
    }

    @Test func zeroLengthCaptionIsRepairedToTheOneFrameFloor() {
        let segments = [
            Self.segment(1, 0, 60, "앞"),
            Self.segment(2, 120, 120, "길이 없는 자막"),
            Self.segment(3, 300, 360, "뒤")
        ]
        let report = SubtitleDamageScanPolicy.scan(segments: segments, fps: Self.fps)
        let finding = try! #require(report.findings.first { $0.kind == .invertedBoundary })
        #expect(finding.proposal?.startFrame == 120)
        #expect(finding.proposal?.endFrame == 121)
    }

    @Test func emptySilenceRowIsNotTreatedAsInverted() {
        let segments = [
            Self.segment(1, 0, 60, "앞"),
            Self.segment(2, 60, 60, "", isGap: true),
            Self.segment(3, 60, 120, "뒤")
        ]
        #expect(SubtitleDamageScanPolicy.scan(segments: segments, fps: Self.fps).isEmpty)
    }

    // MARK: - (c) whole-frame overlap

    @Test func wholeFrameOverlapTrimsTheEarlierRowsEnd() {
        let segments = [
            Self.segment(1, 0, 120, "앞 자막"),
            Self.segment(2, 90, 200, "뒤 자막")
        ]
        let report = SubtitleDamageScanPolicy.scan(segments: segments, fps: Self.fps)
        #expect(report.findings.count == 1)
        let finding = try! #require(report.findings.first)
        #expect(finding.kind == .excessiveOverlap)
        #expect(finding.id == segments[0].id)
        #expect(finding.proposal?.startFrame == 0)
        #expect(finding.proposal?.endFrame == 90)

        let repaired = SubtitleDamageScanPolicy.applyingRepair(
            SubtitleDamageScanPolicy.repairPlan(for: report),
            to: segments
        )
        #expect(Self.frames(repaired[0]) == (0, 90))
        #expect(repaired[1] == segments[1])
    }

    @Test func subFrameNeighbourContactIsNotAnOverlap() {
        // Back-to-back rows sharing one frame boundary are the normal shape.
        let segments = [
            Self.segment(1, 0, 120, "앞 자막"),
            Self.segment(2, 120, 240, "뒤 자막")
        ]
        #expect(SubtitleDamageScanPolicy.scan(segments: segments, fps: Self.fps).isEmpty)
    }

    // MARK: - (d) start-order inversion

    @Test func storedOrderInversionIsRepairedByReorderingOnly() {
        let later = Self.segment(1, 300, 360, "뒤 자막")
        let earlier = Self.segment(2, 0, 60, "앞 자막")
        let report = SubtitleDamageScanPolicy.scan(segments: [later, earlier], fps: Self.fps)
        #expect(report.reordersByStartFrame)
        let finding = try! #require(report.findings.first { $0.kind == .startOrderInversion })
        #expect(finding.id == earlier.id)
        #expect(finding.proposalMovesBoundary == false)

        let plan = SubtitleDamageScanPolicy.repairPlan(for: report)
        #expect(plan.reordersByStartFrame)
        #expect(plan.movedSegmentCount == 0)

        let repaired = SubtitleDamageScanPolicy.applyingRepair(plan, to: [later, earlier])
        #expect(repaired.map(\.id) == [earlier.id, later.id])
        #expect(Self.frames(repaired[0]) == (0, 60))
        #expect(Self.frames(repaired[1]) == (300, 360))
        #expect(repaired.map(\.text) == [earlier.text, later.text])
    }

    // MARK: - Fail-closed gates

    @Test func tooMuchDetectedDamageWithdrawsEveryProposal() {
        var segments: [SubtitleSegment] = []
        var index = 1
        for unit in 0..<6 {
            let base = unit * 600
            segments.append(Self.segment(index, base, base + 120, "정상 자막 텍스트"))
            index += 1
            segments.append(
                Self.segment(index, base + 126, base + 132, "손상된 자막의 긴 텍스트입니다")
            )
            index += 1
        }
        segments.append(Self.segment(index, 3_600, 3_720, "마지막 정상 자막"))

        let report = SubtitleDamageScanPolicy.scan(segments: segments, fps: Self.fps)
        #expect(report.findingCount(of: .collapsedWithHole) == 6)
        #expect(report.withdrewProposalsForImplausibleDamageRatio)
        #expect(report.repairableFindings.isEmpty)
        #expect(report.manualReviewFindings.count == report.findings.count)
        #expect(SubtitleDamageScanPolicy.repairPlan(for: report).isEmpty)
    }

    @Test func repairPlanNeverCarriesAManualReviewFinding() {
        let segments = [
            Self.segment(1, 0, 120, "첫 번째 자막"),
            Self.segment(2, 126, 132, "이렇게 그냥 강당 안에서 상영을 해주네요"),
            Self.segment(3, 327, 447, "다음 자막"),
            // Alone in silence -> manual review only.
            Self.segment(4, 2_000, 2_006, "여기 짧은 자막입니다"),
            Self.segment(5, 4_000, 4_120, "끝 자막")
        ]
        let report = SubtitleDamageScanPolicy.scan(segments: segments, fps: Self.fps)
        let plan = SubtitleDamageScanPolicy.repairPlan(for: report)
        let manualIDs = Set(report.manualReviewFindings.map(\.id))
        #expect(!manualIDs.isEmpty)
        #expect(manualIDs.isDisjoint(with: Set(plan.adjustments.keys)))
    }

    @Test func emptyPlanNeverRewritesTheDocument() {
        let segments = [
            Self.segment(1, 0, 120, "앞 자막"),
            Self.segment(2, 126, 246, "뒤 자막")
        ]
        let report = SubtitleDamageScanPolicy.scan(segments: segments, fps: Self.fps)
        let plan = SubtitleDamageScanPolicy.repairPlan(for: report)
        #expect(plan.isEmpty)
        #expect(SubtitleDamageScanPolicy.applyingRepair(plan, to: segments) == segments)
    }

    // MARK: - Determinism

    @Test func repeatedScansOfTheSameDocumentAreIdentical() {
        let segments = [
            Self.segment(1, 0, 120, "첫 번째 자막"),
            Self.segment(2, 126, 132, "이렇게 그냥 강당 안에서 상영을 해주네요"),
            Self.segment(3, 327, 447, "다음 자막"),
            Self.segment(4, 447, 500, "겹치는 자막"),
            Self.segment(5, 480, 600, "그 다음 자막")
        ]
        let first = SubtitleDamageScanPolicy.scan(segments: segments, fps: Self.fps)
        for _ in 0..<8 {
            #expect(SubtitleDamageScanPolicy.scan(segments: segments, fps: Self.fps) == first)
        }
        // Findings are emitted in timeline order, not hash order.
        #expect(
            first.findings.map(\.currentStartFrame)
                == first.findings.map(\.currentStartFrame).sorted()
        )
        // Applying the same plan twice is a no-op the second time.
        let plan = SubtitleDamageScanPolicy.repairPlan(for: first)
        let once = SubtitleDamageScanPolicy.applyingRepair(plan, to: segments)
        #expect(SubtitleDamageScanPolicy.applyingRepair(plan, to: once) == once)
    }
}
