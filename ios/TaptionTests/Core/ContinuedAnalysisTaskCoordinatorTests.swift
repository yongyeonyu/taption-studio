import Foundation
import Testing
@testable import Taption

struct ContinuedAnalysisTaskCoordinatorTests {
    @Test func componentTitlesUseRequestedProductNames() {
        #expect(ContinuedAnalysisComponent.vad.displayTitle == "VAD")
        #expect(ContinuedAnalysisComponent.videoCutAnalysis.displayTitle == "Clip Analysis")
        #expect(ContinuedAnalysisComponent.autoCaption.displayTitle == "Auto Caption")
    }

    @Test func activeComponentTitlesJoinInStablePlusOrder() {
        let cases: [(Set<ContinuedAnalysisComponent>, String)] = [
            ([.vad], "VAD"),
            ([.videoCutAnalysis], "Clip Analysis"),
            ([.autoCaption], "Auto Caption"),
            ([.vad, .videoCutAnalysis], "VAD + Clip Analysis"),
            ([.vad, .autoCaption], "VAD + Auto Caption"),
            ([.videoCutAnalysis, .autoCaption], "Clip Analysis + Auto Caption"),
            ([.vad, .videoCutAnalysis, .autoCaption], "VAD + Clip Analysis + Auto Caption")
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
}
