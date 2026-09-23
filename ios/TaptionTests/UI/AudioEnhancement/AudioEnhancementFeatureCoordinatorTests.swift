import XCTest
@testable import Taption

@MainActor
final class AudioEnhancementFeatureCoordinatorTests: XCTestCase {
    func testNoiseStepPresentationPreservesEveryLegacyLevelOnReopen() throws {
        let suite = "AudioEnhancementSteps.\(UUID().uuidString)"
        let preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        for raw: Int32 in 0...10 {
            let coordinator = AudioEnhancementFeatureCoordinator(preferences: preferences)
            let pipeline = AudioEnhancementPipelineSettings(
                webRTC: .init(noiseReductionLevel: raw, speechEnhancementLevel: 7),
                clearVoice: .init(enabled: true, noiseReductionLevel: max(1, raw), speechEnhancementLevel: 3))
            coordinator.setPipeline(pipeline)
            _ = AudioEnhancementEngineID.webRTCAudioProcessing.noiseReductionStep(for: raw)
            _ = AudioEnhancementEngineID.taptionClearVoice.noiseReductionStep(for: max(1, raw))
            let reopened = AudioEnhancementFeatureCoordinator(preferences: preferences)
            XCTAssertEqual(reopened.state.pipeline, pipeline, "Presenting a grouped step must not quantize stored audio settings")
        }
    }

    func testVADFilterPreparationFailsClosedWithoutLocalMedia() async {
        let model = ContentViewModel(previewMode: true)
        var pipeline = AudioEnhancementPipelineSettings()
        pipeline.webRTC.enabled = true
        model.audioEnhancementSessionOwner.featureCoordinator.setPipeline(pipeline)
        model.setAudioEnhancementApplyFilter(true)
        let ready = await model.prepareAudioEnhancementForVAD()
        XCTAssertFalse(ready)
        XCTAssertFalse(model.audioEnhancementSessionOwner.featureCoordinator.state.isEnabled)
    }

    func testVADWithBothFiltersOffDoesNotStartProcessing() async {
        let model = ContentViewModel(previewMode: true)
        model.audioEnhancementSessionOwner.featureCoordinator.setPipeline(
            .init(webRTC: .init(noiseReductionLevel: 0))
        )
        let ready = await model.prepareAudioEnhancementForVAD()
        XCTAssertTrue(ready)
        XCTAssertNil(model.audioEnhancementSessionOwner.task)
        XCTAssertFalse(model.audioEnhancementSessionOwner.featureCoordinator.state.isEnabled)
    }

    func testTurningEveryFilterOffClearsStaleApplyIntentAndLetsVADContinue() async {
        let model = ContentViewModel(previewMode: true)
        model.setAudioEnhancementApplyFilter(true)
        XCTAssertTrue(model.audioEnhancementSessionOwner.featureCoordinator.state.isApplyRequested)
        model.audioEnhancementSessionOwner.featureCoordinator.setPipeline(
            .init(webRTC: .init(noiseReductionLevel: 0))
        )

        let ready = await model.prepareAudioEnhancementForVAD()

        XCTAssertTrue(ready)
        XCTAssertFalse(model.audioEnhancementSessionOwner.featureCoordinator.state.isApplyRequested)
        XCTAssertFalse(model.audioEnhancementSessionOwner.featureCoordinator.state.isEnabled)
        XCTAssertNil(model.audioEnhancementSessionOwner.task)
    }

    func testPipelineDefaultsAndIndependentPreferencesSurviveReopen() throws {
        let suite = "AudioEnhancementTests.\(UUID().uuidString)"
        let preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        let coordinator = AudioEnhancementFeatureCoordinator(preferences: preferences)
        var pipeline = coordinator.state.pipeline
        XCTAssertTrue(pipeline.webRTC.enabled)
        XCTAssertFalse(pipeline.clearVoice.enabled)
        XCTAssertEqual(pipeline.webRTC.noiseReductionLevel, 5)
        XCTAssertEqual(pipeline.webRTC.speechEnhancementLevel, 5)
        XCTAssertEqual(pipeline.clearVoice.noiseReductionLevel, 5)
        XCTAssertEqual(pipeline.clearVoice.speechEnhancementLevel, 5)
        pipeline.webRTC.noiseReductionLevel = 10
        pipeline.clearVoice.speechEnhancementLevel = 1
        coordinator.setPipeline(pipeline)
        let reopened = AudioEnhancementFeatureCoordinator(preferences: preferences)
        XCTAssertEqual(reopened.state.pipeline, pipeline)
        pipeline.webRTC.noiseReductionLevel = 0
        reopened.setPipeline(pipeline)
        XCTAssertFalse(reopened.state.pipeline.webRTC.enabled)
        XCTAssertEqual(reopened.state.pipeline.webRTC.noiseReductionLevel, 0)
        XCTAssertEqual(reopened.state.pipeline.clearVoice.noiseReductionLevel, 5)
    }

    func testPipelineRejectsDisabledAndUnavailableStagesWithoutStarting() {
        let coordinator = AudioEnhancementFeatureCoordinator(availableEngines: [.taptionClearVoice])
        var pipeline = AudioEnhancementPipelineSettings(
            webRTC: .init(noiseReductionLevel: 0)
        )
        XCTAssertThrowsError(try coordinator.beginRun(settings: .init(pipeline: pipeline)))
        pipeline.webRTC.noiseReductionLevel = 5
        pipeline.clearVoice.enabled = true
        coordinator.selectEngine(.taptionClearVoice)
        XCTAssertThrowsError(try coordinator.beginRun(settings: .init(pipeline: pipeline))) { error in
            XCTAssertEqual(error as? AudioEnhancementFeatureError, .engineUnavailable(.webRTCAudioProcessing))
        }
        XCTAssertEqual(coordinator.state.phase, .idle)
    }

    func testRunningPipelineCannotBeChangedByControls() throws {
        let coordinator = AudioEnhancementFeatureCoordinator()
        var pipeline = AudioEnhancementPipelineSettings()
        pipeline.webRTC.enabled = true
        _ = try coordinator.beginRun(settings: .init(pipeline: pipeline))
        var changed = pipeline
        changed.clearVoice.enabled = true
        coordinator.setPipeline(changed)
        XCTAssertEqual(coordinator.state.pipeline, pipeline)
    }

    func testRebuildKeepsDraftPreferencesAndRunResetsComparison() throws {
        let coordinator = AudioEnhancementFeatureCoordinator()
        var pipeline = AudioEnhancementPipelineSettings()
        pipeline.webRTC.enabled = true
        pipeline.webRTC.noiseReductionLevel = 9
        coordinator.setPipeline(pipeline)
        coordinator.restorePersistedSelection(engine: .taptionClearVoice, selection: .enhanced, derivativeID: "old")
        XCTAssertEqual(coordinator.state.pipeline, pipeline)
        XCTAssertEqual(coordinator.state.comparison, .enhanced)
        _ = try coordinator.beginRun(settings: .init(pipeline: pipeline))
        XCTAssertEqual(coordinator.state.comparison, .original)
        XCTAssertEqual(coordinator.state.pipeline, pipeline)
    }

    func testDefaultsOffWithWebRTCRequested() {
        let coordinator = AudioEnhancementFeatureCoordinator()

        XCTAssertFalse(coordinator.state.isEnabled)
        XCTAssertEqual(coordinator.state.requestedEngine, .webRTCAudioProcessing)
        XCTAssertEqual(coordinator.state.phase, .idle)
        XCTAssertNil(coordinator.state.activeDerivativeID)
    }

    func testApplyFilterToggleOnlyStoresIntentUntilVADPreparation() {
        let model = ContentViewModel(previewMode: true)
        model.audioEnhancementSessionOwner.featureCoordinator.setPipeline(.init())

        model.setAudioEnhancementApplyFilter(true)

        XCTAssertTrue(model.audioEnhancementSessionOwner.featureCoordinator.state.isApplyRequested)
        XCTAssertFalse(model.audioEnhancementSessionOwner.featureCoordinator.state.isEnabled)
        XCTAssertNil(model.audioEnhancementSessionOwner.task)
        XCTAssertNil(model.audioEnhancementProgress)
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
        model.setAudioEnhancementApplyFilter(true)
        XCTAssertTrue(model.audioEnhancementSessionOwner.featureCoordinator.state.isApplyRequested)

        model.stopAudioEnhancement()

        XCTAssertThrowsError(try token.check()) { error in
            XCTAssertEqual(error as? AudioEnhancementError, .cancelled)
        }
        XCTAssertNil(model.audioEnhancementSessionOwner.runToken)
        XCTAssertNil(model.audioEnhancementSessionOwner.task)
        XCTAssertNil(model.audioEnhancementProgress)
        XCTAssertFalse(model.audioEnhancementSessionOwner.featureCoordinator.state.isApplyRequested)
        XCTAssertFalse(model.audioEnhancementSessionOwner.featureCoordinator.state.isEnabled)
    }

    func testRunAutoCreatesProjectBeforeProcessingUnsavedLocalMedia() async throws {
        try await assertRunCreatesProject(settings: .init(noiseReductionLevel: 1, speechEnhancementLevel: 1))
    }

    func testPipelineRunPersistsBothStagesAndReopensWithoutRerunning() async throws {
        var pipeline = AudioEnhancementPipelineSettings()
        pipeline.webRTC.enabled = true
        pipeline.clearVoice.enabled = true
        pipeline.webRTC.noiseReductionLevel = 3
        pipeline.clearVoice.speechEnhancementLevel = 8
        try await assertRunCreatesProject(settings: .init(pipeline: pipeline))
    }

    private func assertRunCreatesProject(settings: AudioEnhancementSettings) async throws {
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

        if let pipeline = settings.pipeline {
            model.audioEnhancementSessionOwner.featureCoordinator.setPipeline(pipeline)
            let previewReady = await model.prepareAudioEnhancementForVAD(apply: false)
            XCTAssertTrue(previewReady)
            XCTAssertFalse(model.audioEnhancementSessionOwner.featureCoordinator.state.isEnabled)
        } else {
            model.runAudioEnhancement(settings: settings)
            XCTAssertEqual(model.audioEnhancementProgress, 0)
            XCTAssertNotNil(model.audioEnhancementSessionOwner.task)
        }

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
        XCTAssertEqual(model.audioEnhancementSessionOwner.featureCoordinator.state.resultMetadata?.settings, settings)
        if let pipeline = settings.pipeline {
            var changed = pipeline
            changed.clearVoice.noiseReductionLevel = 9
            model.audioEnhancementSessionOwner.featureCoordinator.setPipeline(changed)
            model.applyAudioEnhancement()
            XCTAssertFalse(model.audioEnhancementSessionOwner.featureCoordinator.state.isEnabled)
            model.audioEnhancementSessionOwner.featureCoordinator.setPipeline(pipeline)
            model.setAudioEnhancementApplyFilter(true)
            XCTAssertTrue(model.audioEnhancementSessionOwner.featureCoordinator.state.isApplyRequested)
            XCTAssertFalse(model.audioEnhancementSessionOwner.featureCoordinator.state.isEnabled)
            XCTAssertNil(model.audioEnhancementSessionOwner.task)
            let applied = await model.prepareAudioEnhancementForVAD()
            XCTAssertTrue(applied)
            XCTAssertTrue(model.audioEnhancementSessionOwner.featureCoordinator.state.isEnabled)
            let derivative = try XCTUnwrap(
                model.audioEnhancementSessionOwner.featureCoordinator.state.activeDerivativeID
            )
            model.setAudioEnhancementApplyFilter(false)
            XCTAssertFalse(model.audioEnhancementSessionOwner.featureCoordinator.state.isApplyRequested)
            XCTAssertFalse(model.audioEnhancementSessionOwner.featureCoordinator.state.isEnabled)
            XCTAssertEqual(
                model.audioEnhancementSessionOwner.featureCoordinator.state.resultMetadata?.settings,
                settings
            )
            if case .ready(_, let cachedDerivative) = model.audioEnhancementSessionOwner
                .featureCoordinator.state.phase {
                XCTAssertEqual(cachedDerivative, derivative)
            } else {
                XCTFail("Bypassing must retain the validated derivative for reuse")
            }
            model.setAudioEnhancementApplyFilter(true)
            XCTAssertTrue(model.audioEnhancementSessionOwner.featureCoordinator.state.isApplyRequested)
            let reused = await model.prepareAudioEnhancementForVAD()
            XCTAssertTrue(reused)
            XCTAssertEqual(model.audioEnhancementSessionOwner.featureCoordinator.state.activeDerivativeID, derivative)
            XCTAssertNil(model.audioEnhancementSessionOwner.task)
            model.setAudioEnhancementApplyFilter(false)
            model.restoreAudioEnhancementOnProjectOpen(projectURL: projectURL, sourceMediaURL: mediaURL)
            XCTAssertEqual(model.audioEnhancementSessionOwner.featureCoordinator.state.pipeline, pipeline)
            XCTAssertFalse(model.audioEnhancementSessionOwner.featureCoordinator.state.isApplyRequested)
            XCTAssertFalse(model.audioEnhancementSessionOwner.featureCoordinator.state.isEnabled)
            XCTAssertEqual(
                model.audioEnhancementSessionOwner.featureCoordinator.state.resultMetadata?.settings,
                settings
            )
            guard case .ready = model.audioEnhancementSessionOwner.featureCoordinator.state.phase else {
                XCTFail("Reopening an original selection must retain the validated derivative")
                return
            }
            model.setAudioEnhancementApplyFilter(true)
            let reapplied = await model.prepareAudioEnhancementForVAD()
            XCTAssertTrue(reapplied)
            XCTAssertTrue(model.audioEnhancementSessionOwner.featureCoordinator.state.isEnabled)
            XCTAssertNil(model.audioEnhancementSessionOwner.task)
            var draft = pipeline
            draft.webRTC.noiseReductionLevel = 10
            model.audioEnhancementSessionOwner.featureCoordinator.setPipeline(draft)
            model.restoreAudioEnhancementOnProjectOpen(projectURL: projectURL, sourceMediaURL: mediaURL)
            XCTAssertEqual(model.audioEnhancementSessionOwner.featureCoordinator.state.pipeline, draft)
        }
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
