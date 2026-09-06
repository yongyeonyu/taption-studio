import Foundation
import Testing
@testable import Taption

struct ContinuedAnalysisTaskCoordinatorTests {
    @Test func componentTitlesUseRequestedProductNames() {
        #expect(ContinuedAnalysisComponent.vad.displayTitle == "VAD")
        #expect(ContinuedAnalysisComponent.videoCutAnalysis.displayTitle == "Clip Analysis")
        #expect(ContinuedAnalysisComponent.autoCaption.displayTitle == "Auto Caption")
        #expect(ContinuedAnalysisComponent.translation.displayTitle == "Auto Translation")
        #expect(
            ContinuedAnalysisComponent.translation.displayTitle(
                using: AppUILocalization(language: .korean)
            ) == "자동 번역"
        )
    }

    @Test func activeComponentTitlesJoinInStablePlusOrder() {
        let cases: [(Set<ContinuedAnalysisComponent>, String)] = [
            ([.vad], "VAD"),
            ([.videoCutAnalysis], "Clip Analysis"),
            ([.autoCaption], "Auto Caption"),
            ([.vad, .videoCutAnalysis], "VAD + Clip Analysis"),
            ([.vad, .autoCaption], "VAD + Auto Caption"),
            ([.videoCutAnalysis, .autoCaption], "Clip Analysis + Auto Caption"),
            ([.vad, .videoCutAnalysis, .autoCaption], "VAD + Clip Analysis + Auto Caption"),
            (
                [.autoCaption, .translation],
                "Auto Caption + Auto Translation"
            )
        ]

        for (components, expected) in cases {
            #expect(ContinuedAnalysisComponent.joinedDisplayTitle(for: components) == expected)
        }
    }

    @Test func expirationPreservesForegroundWorkAndCancelsOnlyInBackground() {
        #expect(
            ContinuedAnalysisExpirationDisposition.resolve(applicationIsBackgrounded: false)
                == .preserveForegroundRuntime
        )
        #expect(
            ContinuedAnalysisExpirationDisposition.resolve(applicationIsBackgrounded: true)
                == .cancelBackgroundRuntime
        )
    }

    @Test func foregroundAnalysisDoesNotQueueADetachedSystemTask() throws {
        let source = try coordinatorSource()
        let requestStart = try #require(
            source.range(of: "let request = BGContinuedProcessingTaskRequest(")?.lowerBound
        )
        let requestEnd = try #require(
            source[requestStart...].range(of: "request.requiredResources = []")?.upperBound
        )
        let requestConfiguration = source[requestStart..<requestEnd]

        #expect(requestConfiguration.contains("request.strategy = .fail"))
        #expect(!requestConfiguration.contains("request.strategy = .queue"))
    }

    @Test func staleSystemTaskCannotAttachToOrExpireAnotherAnalysisSession() throws {
        let source = try coordinatorSource()
        let attachStart = try #require(
            source.range(of: "    private func attach(_ task: BGTask)")?.lowerBound
        )
        let fallbackStart = try #require(
            source[attachStart...].range(of: "    private func beginFallbackBackgroundTask")?.lowerBound
        )
        let attachSource = source[attachStart..<fallbackStart]

        #expect(attachSource.contains("guard sessionIdentifier == task.identifier, isActive else"))
        #expect(attachSource.contains("continued_analysis_stale_task_ignored"))
        #expect(
            attachSource.contains(
                "guard coordinator.sessionIdentifier == task.identifier,\n                      coordinator.continuedTask === task else"
            )
        )
        #expect(attachSource.contains("continued_analysis_stale_expiration_ignored"))
        #expect(attachSource.contains("task.setTaskCompleted(success: true)"))
    }

    @Test func physicalVADProofPublishesStartedAfterSchedulingWithAnObservationWindow() throws {
        let source = try String(contentsOf: Self.videoAnalysisRunnerURL, encoding: .utf8)
        let proofStart = try #require(
            source.range(of: "let isBackgroundVADProof =")?.lowerBound
        )
        let proofSource = source[proofStart...]
        let schedule = try #require(
            proofSource.range(
                of: "startManualWaveformSpeechRegionDetection(reason: .settingsChange)"
            )?.lowerBound
        )
        let started = try #require(
            proofSource.range(of: "betaDeviceTestAccessibilityStatus = \"vad_background_started\"")?.lowerBound
        )
        let observationWindow = try #require(
            proofSource.range(of: "Task.sleep(nanoseconds: 1_000_000_000)")?.lowerBound
        )
        let completionWait = try #require(
            proofSource.range(of: "let vadOffCompleted = await waitForVideoAnalysisTasks(")?.lowerBound
        )

        #expect(schedule < started)
        #expect(started < observationWindow)
        #expect(observationWindow < completionWait)
    }

    @Test func finalOwnerCompletesWithoutPublishingAnEmptyRunningState() throws {
        let source = try coordinatorSource()
        let finishStart = try #require(
            source.range(of: "    func finish(")?.lowerBound
        )
        let attachStart = try #require(
            source[finishStart...].range(of: "    #if os(iOS)")?.lowerBound
        )
        let finishSource = source[finishStart..<attachStart]

        #expect(
            finishSource.contains(
                "if pendingComponents.isEmpty {\n            completeSession(success: componentFailures.isEmpty)\n        } else {\n            publishProgress()"
            )
        )
        #expect(!finishSource.contains("publishProgress()\n        guard pendingComponents.isEmpty"))
    }

    @Test @MainActor func ownerLeasePreventsStaleOrCrossOperationCompletion() {
        let coordinator = ContinuedAnalysisTaskCoordinator()
        let autoCaption = coordinator.begin(components: [.autoCaption, .vad])
        let independentVAD = coordinator.begin(components: [.vad])

        coordinator.finish(.vad, success: false, lease: autoCaption)
        #expect(coordinator.isActive)

        coordinator.finish(.vad, success: true, lease: autoCaption)
        coordinator.finish(.autoCaption, success: false, lease: independentVAD)
        #expect(coordinator.isActive)

        coordinator.finish(.autoCaption, success: true, lease: autoCaption)
        #expect(coordinator.isActive)

        coordinator.finish(.vad, success: true, lease: independentVAD)
        #expect(!coordinator.isActive)
    }

    @Test @MainActor func completedGenerationRejectsLateUpdateAndFinishCallbacks() {
        let coordinator = ContinuedAnalysisTaskCoordinator()
        let completedLease = coordinator.begin(components: [.vad])
        coordinator.update(.vad, progress: 0.75, lease: completedLease)
        coordinator.finish(.vad, success: true, lease: completedLease)
        #expect(!coordinator.isActive)

        let currentLease = coordinator.begin(components: [.vad])
        coordinator.update(.vad, progress: 1, lease: completedLease)
        coordinator.finish(.vad, success: false, lease: completedLease)
        #expect(coordinator.isActive)

        coordinator.update(.vad, progress: 1, lease: currentLease)
        coordinator.finish(.vad, success: true, lease: currentLease)
        #expect(!coordinator.isActive)
    }

    @Test @MainActor func retryClearsAnInactiveComponentsPreviousFailure() throws {
        let coordinator = ContinuedAnalysisTaskCoordinator()
        let vad = coordinator.begin(components: [.vad])
        let failedTranslation = coordinator.begin(components: [.translation])
        coordinator.finish(.translation, success: false, lease: failedTranslation)

        let retry = coordinator.begin(components: [.translation])
        let failures = try #require(
            Mirror(reflecting: coordinator).children.first {
                $0.label == "componentFailures"
            }?.value as? Set<ContinuedAnalysisComponent>
        )
        #expect(failures.isEmpty)

        coordinator.finish(.translation, success: true, lease: retry)
        coordinator.finish(.vad, success: true, lease: vad)
        #expect(!coordinator.isActive)
    }

    private func coordinatorSource() throws -> String {
        let sourceURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(
                "Taption/Core/Common/Utilities/ContinuedAnalysisTaskCoordinator.swift"
            )
        return try String(contentsOf: sourceURL, encoding: .utf8)
    }

    private static var videoAnalysisRunnerURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Taption/test/BetaDeviceTestRunner+VideoAnalysis.swift")
    }
}
