import Foundation
import Testing
import TaptionVideoOutputKit
@testable import Taption

/// Pins the two rules behind the export popup's heat notice.
///
/// The notice is a claim that the export is deliberately slower than it could be.
/// A claim like that has to be true on both axes, or the popup either lies about
/// an operation that is not being paced down, or stays quiet while the loop
/// sleeps — which is the frozen-progress-bar complaint this notice exists to
/// answer.
@Suite struct SubtitleVideoExportThermalNoticeTests {
    @Test func noticeAppliesOnlyToTheTwoRenderLoopsThatReadTheThermalPolicy() {
        #expect(SubtitleVideoExportThermalNotice.applies(to: .subtitleOnly))
        #expect(SubtitleVideoExportThermalNotice.applies(to: .videoWithSubtitles))
        #expect(!SubtitleVideoExportThermalNotice.applies(to: .fcpxmlIncludeVideo))
        #expect(!SubtitleVideoExportThermalNotice.applies(to: .lumaProjectPackage))
    }

    @Test func noticeTracksExactlyTheStatesWhereThePolicySlowsTheLoop() {
        // THM018 ladder: only the degraded rung (`.critical`) paces the export.
        #expect(!SubtitleVideoExportThermalNotice.isPacedForHeat(.serious))
        #expect(SubtitleVideoExportThermalNotice.isPacedForHeat(.critical))
        #expect(!SubtitleVideoExportThermalNotice.isPacedForHeat(.nominal))
        #expect(!SubtitleVideoExportThermalNotice.isPacedForHeat(.fair))
        for state in [ProcessInfo.ThermalState.nominal, .fair, .serious, .critical] {
            #expect(SubtitleVideoExportThermalNotice.isPacedForHeat(state)
                == ThermalWorkloadPolicy.isDegraded(state))
        }
    }

    @Test func noticeNeedsBothAThrottledOperationAndAThrottlingState() {
        #expect(
            SubtitleVideoExportThermalNotice.shouldShow(
                operation: .videoWithSubtitles,
                thermalState: .critical
            )
        )
        #expect(
            !SubtitleVideoExportThermalNotice.shouldShow(
                operation: .videoWithSubtitles,
                thermalState: .serious
            )
        )
        #expect(
            !SubtitleVideoExportThermalNotice.shouldShow(
                operation: .videoWithSubtitles,
                thermalState: .nominal
            )
        )
        #expect(
            !SubtitleVideoExportThermalNotice.shouldShow(
                operation: .lumaProjectPackage,
                thermalState: .critical
            )
        )
    }

    @Test func noticeAgreesWithTheThrottlePolicyForEveryThermalState() {
        // If the policy starts or stops pacing at a state and the notice does not
        // follow, the popup will claim a slowdown that is not happening (or miss
        // one that is). Low power mode is excluded on purpose: it paces the loop
        // too, but the notice is worded about heat, not about battery.
        for state in [
            ProcessInfo.ThermalState.nominal,
            .fair,
            .serious,
            .critical
        ] {
            let throttled = ExportThermalThrottlePolicy.decision(
                thermalState: state,
                lowPowerModeEnabled: false
            ) != .proceed
            #expect(
                SubtitleVideoExportThermalNotice.isPacedForHeat(state) == throttled,
                "thermal notice disagrees with the throttle policy at \(state)"
            )
        }
    }

    @Test func noticeIsAuthoredInEnglishAndKorean() {
        // A notice the owner's language cannot render is worse than a bar that
        // merely looks stuck.
        #expect(
            AppLanguageCatalog.authoredText(
                variable: "subtitleVideoExportThermalSlowdownMessage",
                language: .english
            ) == "The device is warm, so rendering slows down for a while. It keeps running."
        )
        #expect(
            AppLanguageCatalog.authoredText(
                variable: "subtitleVideoExportThermalSlowdownMessage",
                language: .korean
            ) == "기기 발열로 잠시 느려집니다. 렌더링은 계속 진행됩니다."
        )
    }
}
