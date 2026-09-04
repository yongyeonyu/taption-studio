import XCTest
@testable import Taption

@MainActor
final class AudioEnhancementFeatureCoordinatorTests: XCTestCase {
    func testDefaultsOffWithWebRTCRequested() {
        let coordinator = AudioEnhancementFeatureCoordinator()

        XCTAssertFalse(coordinator.state.isEnabled)
        XCTAssertEqual(coordinator.state.requestedEngine, .webRTCAudioProcessing)
        XCTAssertEqual(coordinator.state.phase, .idle)
        XCTAssertNil(coordinator.state.activeDerivativeID)
    }

    func testUnavailableClearVoiceFailsWithoutFallback() {
        let coordinator = AudioEnhancementFeatureCoordinator(
            availableEngines: [.webRTCAudioProcessing]
        )
        coordinator.selectEngine(.taptionClearVoice)

        XCTAssertThrowsError(try coordinator.beginRun()) { error in
            XCTAssertEqual(
                error as? AudioEnhancementFeatureError,
                .engineUnavailable(.taptionClearVoice)
            )
        }
        XCTAssertEqual(coordinator.state.requestedEngine, .taptionClearVoice)
        XCTAssertEqual(coordinator.state.phase, .idle)
    }

    func testRunMustFinishBeforeApply() throws {
        let coordinator = AudioEnhancementFeatureCoordinator()
        coordinator.selectEngine(.webRTCAudioProcessing)

        let run = try coordinator.beginRun()
        XCTAssertEqual(coordinator.state.phase, .running(run))
        XCTAssertThrowsError(try coordinator.apply(generationID: run.generationID)) { error in
            XCTAssertEqual(error as? AudioEnhancementFeatureError, .invalidTransition)
        }

        try coordinator.finishRun(run, derivativeID: "filtered-audio-v1")
        XCTAssertFalse(coordinator.state.isEnabled)
        XCTAssertEqual(
            coordinator.state.phase,
            .ready(run, derivativeID: "filtered-audio-v1")
        )

        try coordinator.apply(generationID: run.generationID)
        XCTAssertTrue(coordinator.state.isEnabled)
        XCTAssertEqual(coordinator.state.activeDerivativeID, "filtered-audio-v1")
        XCTAssertEqual(
            coordinator.state.phase,
            .applied(run, derivativeID: "filtered-audio-v1")
        )
    }

    func testNewRunRejectsStaleCompletion() throws {
        let coordinator = AudioEnhancementFeatureCoordinator()
        coordinator.selectEngine(.webRTCAudioProcessing)
        let staleRun = try coordinator.beginRun()
        let currentRun = try coordinator.beginRun()

        XCTAssertThrowsError(
            try coordinator.finishRun(staleRun, derivativeID: "stale")
        ) { error in
            XCTAssertEqual(error as? AudioEnhancementFeatureError, .staleGeneration)
        }
        XCTAssertEqual(coordinator.state.phase, .running(currentRun))
    }

    func testCancelledRunCannotPublishAResult() throws {
        let coordinator = AudioEnhancementFeatureCoordinator()
        coordinator.selectEngine(.webRTCAudioProcessing)
        let run = try coordinator.beginRun()

        try coordinator.cancel(generationID: run.generationID)
        XCTAssertEqual(coordinator.state.phase, .cancelled(run))
        XCTAssertThrowsError(
            try coordinator.finishRun(run, derivativeID: "cancelled")
        ) { error in
            XCTAssertEqual(error as? AudioEnhancementFeatureError, .staleGeneration)
        }
        XCTAssertNil(coordinator.state.activeDerivativeID)
        XCTAssertFalse(coordinator.state.isEnabled)
    }

    func testStoppingAudioEnhancementCancelsActiveEngineGeneration() throws {
        let model = ContentViewModel(previewMode: false)
        let token = model.audioEnhancementSessionOwner.runCoordinator.begin()
        model.audioEnhancementSessionOwner.runToken = token

        model.stopAudioEnhancement()

        XCTAssertThrowsError(try token.check()) { error in
            XCTAssertEqual(error as? AudioEnhancementError, .cancelled)
        }
        XCTAssertNil(model.audioEnhancementSessionOwner.runToken)
        XCTAssertNil(model.audioEnhancementSessionOwner.task)
        XCTAssertNil(model.audioEnhancementProgress)
        XCTAssertFalse(model.audioEnhancementSessionOwner.featureCoordinator.state.isEnabled)
    }

    func testAdmittedClearVoiceKeepsItsRequestedIdentity() throws {
        let coordinator = AudioEnhancementFeatureCoordinator(
            availableEngines: [.taptionClearVoice]
        )
        coordinator.selectEngine(.taptionClearVoice)

        let run = try coordinator.beginRun()

        XCTAssertEqual(run.requestedEngine, .taptionClearVoice)
        XCTAssertEqual(coordinator.state.phase, .running(run))
    }
}
