import Foundation
import Testing
@testable import TaptionEditorTestSupport

@Suite("Beta device test contracts")
struct BetaDeviceTestContractsTests {
    @Test("Environment values normalize and invalid values fail back safely")
    func environmentConfiguration() {
        let configured = BetaDeviceTestEnvironmentConfiguration.make(
            environment: [
                "TAPTION_BETA_DEVICE_TEST_PLAN": "stt2_refinement",
                "TAPTION_BETA_DEVICE_TEST_DURATION": "60",
                "TAPTION_BETA_DEVICE_TEST_STT2_MODE": "full_comparison",
                "TAPTION_BETA_DEVICE_TEST_STT2_MODEL_ID": "medium_multilingual",
                "TAPTION_BETA_DEVICE_TEST_EXPECTED_CODEC": "H.264 / AVC",
                "TAPTION_BETA_DEVICE_TEST_EXPORT_MODE": "alpha",
                "TAPTION_BETA_DEVICE_TEST_EXPORT_AUDIO_MODE": "edited_aac",
                "TAPTION_BETA_DEVICE_TEST_FORCE_HARDWARE_UNAVAILABLE": "1",
                "TAPTION_BETA_DEVICE_TEST_SPEAKER_ENGINE": "engine_a",
                "TAPTION_BETA_DEVICE_TEST_REQUIRE_SPEAKER_GROUND_TRUTH": "true"
            ],
            supportedSpeakerDiarizationEngineRawValues: ["engine_a"]
        )
        #expect(configured.plan == .stt2Refinement)
        #expect(configured.duration == 60)
        #expect(configured.stt2ExecutionModeRawValue == "full_comparison")
        #expect(configured.stt2ModelIDRawValue == "medium_multilingual")
        #expect(configured.expectedCodec == .h264)
        #expect(configured.encodedVideoMode == .alpha)
        #expect(configured.encodedVideoAudioMode == .editedAAC)
        #expect(configured.simulatesHardwareEncoderUnavailable)
        #expect(!configured.encodedVideoConfigurationValid)
        #expect(configured.speakerDiarizationEngineRawValue == "engine_a")
        #expect(configured.requiresSpeakerDiarizationGroundTruth)

        let fallback = BetaDeviceTestEnvironmentConfiguration.make(
            environment: [
                "TAPTION_BETA_DEVICE_TEST_PLAN": "unknown",
                "TAPTION_BETA_DEVICE_TEST_STT2_MODE": "unknown",
                "TAPTION_BETA_DEVICE_TEST_STT2_MODEL_ID": "unknown",
                "TAPTION_BETA_DEVICE_TEST_EXPORT_MODE": "unknown"
            ]
        )
        #expect(fallback.plan == .nlePlayback)
        #expect(fallback.stt2ExecutionModeRawValue == nil)
        #expect(fallback.stt2ModelIDRawValue == "large_v3_turbo_stt2")
        #expect(fallback.encodedVideoMode == .burned)
        #expect(fallback.encodedVideoConfigurationValid)
    }

    @Test("Sampling uses three distinct half-open cue times")
    func alphaCueSampling() throws {
        let times = BetaDeviceTestAlphaCueSamplingPolicy.sampleTimes(
            start: 2,
            end: 2.5,
            sourceFPS: 59.94
        )
        #expect(times.count == 3)
        #expect(try #require(times.first) > 2)
        #expect(try #require(times.last) < 2.5)
        #expect(BetaDeviceTestAlphaCueSamplingPolicy.hasDistinctPresentationTimes(times))
        #expect(
            !BetaDeviceTestAlphaCueSamplingPolicy.contains(
                presentationTime: 2.5,
                cueStart: 2,
                cueEnd: 2.5
            )
        )
    }

    @Test("Snapshot skip exemption stays opt-in and console-only")
    func snapshotSkipPolicy() {
        #expect(
            BetaDeviceTestEditorSnapshotPolicy.skipStatus(
                editorIsFrontSurface: true,
                skipsWhenEditorNotFrontSurface: true
            ) == nil
        )
        #expect(
            BetaDeviceTestEditorSnapshotPolicy.skipStatus(
                editorIsFrontSurface: false,
                skipsWhenEditorNotFrontSurface: true
            ) == "skipped_console_surface"
        )
    }

    @Test("Autorun parser accepts only package-owned console plans")
    func autorunPolicy() {
        #expect(TestConsoleAutorunSeam.action(forFlagValue: nil) == .none)
        #expect(TestConsoleAutorunSeam.action(forFlagValue: "open") == .openOnly)
        #expect(
            TestConsoleAutorunSeam.action(forFlagValue: "editor_workflow")
                == .runPlan(.editorWorkflow)
        )
        #expect(
            TestConsoleAutorunSeam.action(forFlagValue: "stt2_refinement")
                == .openOnly
        )
        #expect(
            TestConsoleAutorunSeam.resolvedAction(
                forFlagValue: "all",
                isInternalBuild: false
            ) == .none
        )
    }

    @Test("Console run requests keep trigger, directory and status deterministic")
    func consoleRunRequest() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let runID = TestConsoleRunRequest.runID(plan: .videoAnalysis, now: date)
        #expect(runID.hasPrefix("console-video_analysis-"))

        let environment = TestConsoleRunRequest.environment(
            plan: .videoAnalysis,
            runID: runID,
            extraEnvironment: [
                "TAPTION_BETA_DEVICE_TEST": "0",
                "TAPTION_CUSTOM": "value"
            ],
            processEnvironment: ["EXISTING": "1"]
        )
        #expect(environment["TAPTION_BETA_DEVICE_TEST"] == "1")
        #expect(environment["TAPTION_BETA_DEVICE_TEST_PLAN"] == "video_analysis")
        #expect(environment["TAPTION_BETA_DEVICE_TEST_DIRECTORY"]?.hasSuffix(runID) == true)
        #expect(environment["EXISTING"] == "1")
        #expect(environment["TAPTION_CUSTOM"] == "value")

        #expect(TestConsoleRunRequest.status(from: .completed) == .completed)
        #expect(TestConsoleRunRequest.status(from: .failed) == .failed)
        #expect(TestConsoleRunRequest.status(from: .aborted) == .aborted)
    }
}
