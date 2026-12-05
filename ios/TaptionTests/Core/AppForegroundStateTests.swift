import Foundation
import Testing
@_spi(Tuning) import TaptionCutAnalysisKit
@testable import Taption

struct AppForegroundStateTests {
    @Test func inactiveSceneStaysOnTheForegroundComputePath() {
        let state = AppForegroundState()
        state.update(isActive: false, isBackground: false)
        #expect(!state.isActive)
        #expect(!state.isBackground)

        state.update(isActive: false, isBackground: true)
        #expect(state.isBackground)

        state.update(isActive: true, isBackground: false)
        #expect(state.isActive)
        #expect(!state.isBackground)
    }

    @Test func pauseIsIgnoredWhileActiveAndClearedWhenForegroundReturns() {
        let state = AppForegroundState()
        state.pauseAnalysisUntilActive()
        #expect(!state.isAnalysisPausedUntilActive)

        state.update(isActive: false, isBackground: true)
        state.pauseAnalysisUntilActive()
        #expect(state.isAnalysisPausedUntilActive)

        state.update(isActive: false, isBackground: false)
        #expect(state.isAnalysisPausedUntilActive)

        state.update(isActive: true, isBackground: false)
        #expect(!state.isAnalysisPausedUntilActive)
    }

    @Test func legacyBackgroundTimeExpirationPausesClipAnalysisInsteadOfCancelling() {
        #expect(
            VideoCutAnalysisExpirationResponse.resolve(legacyBackgroundTimeExpired: true)
                == .pauseUntilForeground
        )
        #expect(
            VideoCutAnalysisExpirationResponse.resolve(legacyBackgroundTimeExpired: false)
                == .cancel
        )
    }

    @Test(.timeLimit(.minutes(1)))
    func pausedWindowWaitsForForegroundThenRunsWithoutLosingWork() async throws {
        let state = AppForegroundState()
        state.update(isActive: false, isBackground: true)
        state.pauseAnalysisUntilActive()
        let token = CutAnalysisCancellationToken()
        let attempts = AttemptCounter()

        let run = Task {
            try await VideoCutAnalysisWindowedRunner.retryingAfterBackgroundInterruption(
                cancellationToken: token,
                foreground: state
            ) {
                await attempts.increment()
                return 7
            }
        }
        try await Task.sleep(nanoseconds: 700_000_000)
        #expect(await attempts.value == 0)

        state.update(isActive: true, isBackground: false)
        #expect(try await run.value == 7)
        #expect(await attempts.value == 1)
    }

    @Test(.timeLimit(.minutes(1)))
    func cancellingAPausedWindowStopsWithoutRunningIt() async throws {
        let state = AppForegroundState()
        state.update(isActive: false, isBackground: true)
        state.pauseAnalysisUntilActive()
        let token = CutAnalysisCancellationToken()
        let attempts = AttemptCounter()

        let run = Task {
            try await VideoCutAnalysisWindowedRunner.retryingAfterBackgroundInterruption(
                cancellationToken: token,
                foreground: state
            ) {
                await attempts.increment()
                return 7
            }
        }
        token.cancel()
        await #expect(throws: CutAnalysisError.self) { try await run.value }
        #expect(await attempts.value == 0)
    }

    @Test func diagnosticsLogUploadStatusLocalizesTemplateBeforeFillingIt() {
        let korean = AppUILocalization(language: .korean)
        #expect(
            korean.text(
                AppUIStrings.diagnosticsLogICloudExportedTemplate,
                replacements: ["{filename}": "log.zip"]
            ) == "업로드를 시작했습니다: log.zip. 잠시 후 iCloud Drive/FINALiER/FINALiERLogs에 표시됩니다."
        )
        #expect(
            korean.text(
                AppUIStrings.diagnosticsLogPackageFailedTemplate,
                replacements: ["{reason}": "disk"]
            ) == "로그 내보내기 실패: disk"
        )
        #expect(
            AppUILocalization.english.text(
                AppUIStrings.diagnosticsLogICloudExportedTemplate,
                replacements: ["{filename}": "log.zip"]
            ) == AppUIStrings.diagnosticsLogICloudExportedMessage(filename: "log.zip")
        )
    }
}

private actor AttemptCounter {
    private(set) var value = 0
    func increment() { value += 1 }
}
