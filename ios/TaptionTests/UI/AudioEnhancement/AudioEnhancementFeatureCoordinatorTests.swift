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

    func testRunAutoCreatesProjectBeforeProcessingUnsavedLocalMedia() async throws {
        let mediaURL = try XCTUnwrap(
            Bundle(for: Self.self).url(
                forResource: "waveform_frame_alignment_5994",
                withExtension: "mov",
                subdirectory: "Fixtures/WaveformFrameAlignment"
            ) ?? Bundle(for: Self.self).url(
                forResource: "waveform_frame_alignment_5994",
                withExtension: "mov"
            )
        )
        let projectRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: projectRoot) }
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: LocalAISSProjectStore(
                projectDirectoryURL: projectRoot.appendingPathComponent(
                    "project",
                    isDirectory: true
                )
            ),
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.selectedVideoURL = mediaURL
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10.427083,
            currentFrame: 0,
            totalFrames: 625,
            fps: 60_000.0 / 1_001.0,
            resolution: CGSize(width: 320, height: 180),
            sourceName: mediaURL.lastPathComponent
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "Noise filter fixture")
        ]
        XCTAssertNil(model.loadedAISSProjectURL)

        model.runAudioEnhancement(
            engine: .webRTCAudioProcessing,
            noiseReductionLevel: 1,
            speechEnhancementLevel: 1
        )

        XCTAssertEqual(model.audioEnhancementProgress, 0)
        XCTAssertNotNil(model.audioEnhancementSessionOwner.task)

        var becameReady = false
        for _ in 0..<1_000 {
            if case .ready = model.audioEnhancementSessionOwner.featureCoordinator.state.phase {
                becameReady = true
                break
            }
            try await Task.sleep(nanoseconds: 20_000_000)
        }

        XCTAssertTrue(becameReady, model.statusMessage)
        let projectURL = try XCTUnwrap(model.loadedAISSProjectURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: projectURL.path))
        XCTAssertTrue(
            recorder.events.contains {
                $0.0 == "audio_enhancement_project_prepare_finished"
                    && $0.1["status"] == .string("ready")
            }
        )
        XCTAssertTrue(
            recorder.events.contains {
                $0.0 == "audio_enhancement_run_finished"
                    && $0.1["status"] == .string("ready")
            }
        )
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
