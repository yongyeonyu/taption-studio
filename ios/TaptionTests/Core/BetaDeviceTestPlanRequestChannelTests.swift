import Foundation
import TaptionEditorTestSupport
import Testing
@testable import Taption

#if DEBUG

struct BetaDeviceTestPlanRequestChannelTests {
    private let processEnvironment = [
        "PATH": "/usr/bin",
        "TAPTION_BETA_DEVICE_TEST_DURATION": "180"
    ]

    private func decide(_ json: String) -> BetaDeviceTestPlanRequestChannel.Decision {
        BetaDeviceTestPlanRequestChannel.decide(
            requestFile: .contents(Data(json.utf8)),
            processEnvironment: processEnvironment
        )
    }

    // MARK: - No-file passthrough

    @Test func absentFilePassesEnvironmentThroughUnchanged() {
        let decision = BetaDeviceTestPlanRequestChannel.decide(
            requestFile: .absent,
            processEnvironment: processEnvironment
        )

        #expect(decision.effectiveEnvironment == processEnvironment)
        #expect(!decision.shouldConsumeRequestFile)
        #expect(decision.rejectionReason == nil)
        #expect(decision.acceptedRequest == nil)
    }

    // MARK: - Trigger synthesis

    @Test func validRequestAloneSynthesizesTriggerFlag() {
        let decision = decide(#"{"schema_version": 1}"#)

        #expect(decision.rejectionReason == nil)
        #expect(decision.shouldConsumeRequestFile)
        #expect(decision.acceptedRequest != nil)
        #expect(decision.effectiveEnvironment["TAPTION_BETA_DEVICE_TEST"] == "1")
        // Unrelated process environment entries are preserved.
        #expect(decision.effectiveEnvironment["PATH"] == "/usr/bin")
    }

    @Test func requestCannotDisableTriggerFlagThroughOverrides() {
        let decision = decide(
            #"{"schema_version": 1, "environment": {"TAPTION_BETA_DEVICE_TEST": "0"}}"#
        )

        #expect(decision.rejectionReason == nil)
        #expect(decision.effectiveEnvironment["TAPTION_BETA_DEVICE_TEST"] == "1")
    }

    // MARK: - File-over-env precedence

    @Test func fileOverridesWinOverProcessEnvironment() {
        let decision = decide(
            #"{"schema_version": 1, "environment": {"TAPTION_BETA_DEVICE_TEST_DURATION": "60"}}"#
        )

        #expect(decision.rejectionReason == nil)
        #expect(decision.effectiveEnvironment["TAPTION_BETA_DEVICE_TEST_DURATION"] == "60")
        // The effective environment feeds the existing parser end to end.
        let configuration = BetaDeviceTestEnvironmentConfiguration.make(
            environment: decision.effectiveEnvironment
        )
        #expect(configuration.duration == 60)
    }

    @Test func typedPlanFieldWinsOverEnvironmentOverride() {
        let decision = decide(
            """
            {
              "schema_version": 1,
              "plan": "editor_workflow",
              "environment": {"TAPTION_BETA_DEVICE_TEST_PLAN": "basic_features"}
            }
            """
        )

        #expect(decision.rejectionReason == nil)
        #expect(decision.effectiveEnvironment["TAPTION_BETA_DEVICE_TEST_PLAN"] == "editor_workflow")
    }

    // MARK: - Plan mapping

    @Test func planFieldMapsThroughExistingConfigurationParser() {
        let decision = decide(#"{"schema_version": 1, "plan": "editor_workflow"}"#)

        #expect(decision.rejectionReason == nil)
        let configuration = BetaDeviceTestEnvironmentConfiguration.make(
            environment: decision.effectiveEnvironment
        )
        #expect(configuration.plan == .editorWorkflow)
    }

    @Test func stt2ExecutionModeMapsThroughExistingConfigurationParser() {
        let configuration = BetaDeviceTestEnvironmentConfiguration.make(
            environment: [
                "TAPTION_BETA_DEVICE_TEST_PLAN": "stt2_refinement",
                "TAPTION_BETA_DEVICE_TEST_STT2_MODE": "full_comparison",
                "TAPTION_BETA_DEVICE_TEST_STT2_MODEL_ID": "medium_multilingual"
            ]
        )

        #expect(configuration.plan == .stt2Refinement)
        #expect(configuration.stt2ExecutionModeRawValue == "full_comparison")
        #expect(configuration.stt2ModelIDRawValue == "medium_multilingual")
        #expect(
            BetaDeviceTestEnvironmentConfiguration.make(
                environment: ["TAPTION_BETA_DEVICE_TEST_STT2_MODE": "selective"]
            ).stt2ExecutionModeRawValue == "selective"
        )
        #expect(
            BetaDeviceTestEnvironmentConfiguration.make(
                environment: ["TAPTION_BETA_DEVICE_TEST_STT2_MODE": "unknown"]
            ).stt2ExecutionModeRawValue == nil
        )
    }

    @Test func stt2ModelFallsBackToLegacyTurboWhenUnsetOrUnknown() {
        #expect(
            BetaDeviceTestEnvironmentConfiguration.make(environment: [:])
                .stt2ModelIDRawValue == "large_v3_turbo_stt2"
        )
        #expect(
            BetaDeviceTestEnvironmentConfiguration.make(
                environment: ["TAPTION_BETA_DEVICE_TEST_STT2_MODEL_ID": "unknown"]
            ).stt2ModelIDRawValue == "large_v3_turbo_stt2"
        )
    }

    @Test func encodedVideoMatrixConfigurationIsExplicitAndFailsBackToSafeDefaults() {
        let configured = BetaDeviceTestEnvironmentConfiguration.make(
            environment: [
                "TAPTION_BETA_DEVICE_TEST_PLAN": "burned_subtitle_export",
                "TAPTION_BETA_DEVICE_TEST_EXPECTED_CODEC": "h264",
                "TAPTION_BETA_DEVICE_TEST_EXPORT_MODE": "alpha",
                "TAPTION_BETA_DEVICE_TEST_EXPORT_AUDIO_MODE": "edited_aac",
                "TAPTION_BETA_DEVICE_TEST_FORCE_HARDWARE_UNAVAILABLE": "1"
            ]
        )

        #expect(configured.expectedCodec == .h264)
        #expect(configured.encodedVideoMode == .alpha)
        #expect(configured.encodedVideoAudioMode == .editedAAC)
        #expect(configured.simulatesHardwareEncoderUnavailable)
        #expect(!configured.encodedVideoConfigurationValid)

        let fallback = BetaDeviceTestEnvironmentConfiguration.make(
            environment: [
                "TAPTION_BETA_DEVICE_TEST_EXPORT_MODE": "unknown",
                "TAPTION_BETA_DEVICE_TEST_EXPORT_AUDIO_MODE": "unknown",
                "TAPTION_BETA_DEVICE_TEST_FORCE_HARDWARE_UNAVAILABLE": "unknown"
            ]
        )
        #expect(fallback.encodedVideoMode == .burned)
        #expect(fallback.encodedVideoAudioMode == .passthrough)
        #expect(!fallback.simulatesHardwareEncoderUnavailable)
        #expect(fallback.encodedVideoConfigurationValid)
    }

    @Test func alphaCueSamplingUsesThreeDistinctInteriorTimes() throws {
        let times = BetaDeviceTestAlphaCueSamplingPolicy.sampleTimes(
            start: 2,
            end: 2.5,
            sourceFPS: 59.94
        )

        #expect(times.count == 3)
        #expect(times == times.sorted())
        #expect(Set(times).count == 3)
        #expect(try #require(times.first) > 2)
        #expect(try #require(times.last) < 2.5)
    }

    @Test func alphaCueSamplingFailsClosedWhenCueCannotContainInteriorSamples() {
        #expect(
            BetaDeviceTestAlphaCueSamplingPolicy.sampleTimes(
                start: 2,
                end: 2,
                sourceFPS: 59.94
            ).isEmpty
        )
        #expect(
            BetaDeviceTestAlphaCueSamplingPolicy.sampleTimes(
                start: 2,
                end: 2.01,
                sourceFPS: 59.94
            ).isEmpty
        )
        #expect(
            BetaDeviceTestAlphaCueSamplingPolicy.sampleTimes(
                start: 2,
                end: 2.5,
                sourceFPS: 0
            ).isEmpty
        )
    }

    @Test func alphaCueSamplingAcceptsOnlyHalfOpenCuePresentationTimes() {
        #expect(
            BetaDeviceTestAlphaCueSamplingPolicy.contains(
                presentationTime: 2.25,
                cueStart: 2,
                cueEnd: 2.5
            )
        )
        #expect(
            !BetaDeviceTestAlphaCueSamplingPolicy.contains(
                presentationTime: 2.5,
                cueStart: 2,
                cueEnd: 2.5
            )
        )
        #expect(
            !BetaDeviceTestAlphaCueSamplingPolicy.contains(
                presentationTime: 1.99,
                cueStart: 2,
                cueEnd: 2.5
            )
        )
        #expect(
            !BetaDeviceTestAlphaCueSamplingPolicy.contains(
                presentationTime: .nan,
                cueStart: 2,
                cueEnd: 2.5
            )
        )
    }

    @Test func alphaCueSamplingRequiresThreeDistinctDecodedPresentationTimes() {
        #expect(
            BetaDeviceTestAlphaCueSamplingPolicy.hasDistinctPresentationTimes(
                [2.01, 2.25, 2.49]
            )
        )
        #expect(
            !BetaDeviceTestAlphaCueSamplingPolicy.hasDistinctPresentationTimes(
                [2.01, 2.01, 2.49]
            )
        )
        #expect(
            !BetaDeviceTestAlphaCueSamplingPolicy.hasDistinctPresentationTimes(
                [2.01, 2.49]
            )
        )
        #expect(
            !BetaDeviceTestAlphaCueSamplingPolicy.hasDistinctPresentationTimes(
                [2.01, .nan, 2.49]
            )
        )
    }

    @Test func unknownPlanNameDelegatesToExistingParserFallback() {
        let decision = decide(#"{"schema_version": 1, "plan": "does_not_exist"}"#)

        // The channel does not validate plan names; make(environment:) falls
        // back to nle_playback exactly as it does for the env channel.
        #expect(decision.rejectionReason == nil)
        #expect(decision.effectiveEnvironment["TAPTION_BETA_DEVICE_TEST_PLAN"] == "does_not_exist")
        let configuration = BetaDeviceTestEnvironmentConfiguration.make(
            environment: decision.effectiveEnvironment
        )
        #expect(configuration.plan == .nlePlayback)
    }

    // MARK: - Run ID mapping

    @Test func runIDMapsToRunDirectoryUnderCachesRoot() {
        let decision = decide(#"{"schema_version": 1, "run_id": "kpd151-demo.01"}"#)

        #expect(decision.rejectionReason == nil)
        #expect(
            decision.effectiveEnvironment["TAPTION_BETA_DEVICE_TEST_DIRECTORY"]
                == "Library/Caches/TaptionBetaDeviceTest/kpd151-demo.01"
        )
    }

    @Test func pathTraversalRunIDIsRejectedButConsumed() {
        let decision = decide(#"{"schema_version": 1, "run_id": "../evil"}"#)

        #expect(decision.rejectionReason == "invalid_run_id")
        #expect(decision.shouldConsumeRequestFile)
        #expect(decision.effectiveEnvironment == processEnvironment)
        #expect(decision.acceptedRequest == nil)
    }

    @Test func runIDValidationRejectsDotComponentsAndSeparators() {
        #expect(BetaDeviceTestPlanRequestChannel.isValidRunID("20260711T045500Z-a1"))
        #expect(!BetaDeviceTestPlanRequestChannel.isValidRunID("."))
        #expect(!BetaDeviceTestPlanRequestChannel.isValidRunID(".."))
        #expect(!BetaDeviceTestPlanRequestChannel.isValidRunID("a/b"))
        #expect(!BetaDeviceTestPlanRequestChannel.isValidRunID("run id"))
    }

    // MARK: - Malformed and unreadable content

    @Test func malformedJSONIsRejectedButConsumed() {
        let decision = decide("this is not json")

        #expect(decision.rejectionReason == "malformed_json")
        #expect(decision.rejectionDetail?.isEmpty == false)
        #expect(decision.shouldConsumeRequestFile)
        #expect(decision.effectiveEnvironment == processEnvironment)
    }

    @Test func nonStringEnvironmentValuesAreRejectedButConsumed() {
        let decision = decide(
            #"{"schema_version": 1, "environment": {"TAPTION_BETA_DEVICE_TEST_DURATION": 60}}"#
        )

        #expect(decision.rejectionReason == "malformed_request")
        #expect(decision.shouldConsumeRequestFile)
        #expect(decision.effectiveEnvironment == processEnvironment)
    }

    @Test func unreadableFileIsRejectedButConsumed() {
        let decision = BetaDeviceTestPlanRequestChannel.decide(
            requestFile: .unreadable(detail: "permission denied"),
            processEnvironment: processEnvironment
        )

        #expect(decision.rejectionReason == "request_file_unreadable")
        #expect(decision.rejectionDetail == "permission denied")
        #expect(decision.shouldConsumeRequestFile)
        #expect(decision.effectiveEnvironment == processEnvironment)
    }

    // MARK: - Schema version

    @Test func missingSchemaVersionIsRejected() {
        let decision = decide(#"{"plan": "editor_workflow"}"#)

        #expect(decision.rejectionReason == "missing_schema_version")
        #expect(decision.shouldConsumeRequestFile)
        #expect(decision.effectiveEnvironment == processEnvironment)
    }

    @Test func unknownFutureSchemaVersionIsRejectedButConsumed() {
        let decision = decide(#"{"schema_version": 2, "plan": "editor_workflow"}"#)

        #expect(decision.rejectionReason == "unsupported_schema_version")
        #expect(decision.rejectionDetail?.contains("2") == true)
        #expect(decision.shouldConsumeRequestFile)
        #expect(decision.effectiveEnvironment == processEnvironment)
    }

    @Test func nonIntegerSchemaVersionIsRejected() {
        let decision = decide(#"{"schema_version": "1"}"#)

        #expect(decision.rejectionReason == "malformed_json")
        #expect(decision.shouldConsumeRequestFile)
    }

    // MARK: - Environment key allowlist

    @Test func environmentKeysOutsideAllowedPrefixesAreRejected() {
        let decision = decide(
            #"{"schema_version": 1, "environment": {"HOME": "/tmp", "AISS_DEBUG_PREMIUM_OVERRIDE": "premium"}}"#
        )

        #expect(decision.rejectionReason == "unsupported_environment_key")
        #expect(decision.rejectionDetail?.contains("HOME") == true)
        #expect(decision.shouldConsumeRequestFile)
        #expect(decision.effectiveEnvironment == processEnvironment)
    }

    @Test func aissPrefixedEnvironmentKeysAreAccepted() {
        let decision = decide(
            #"{"schema_version": 1, "environment": {"AISS_DEBUG_PREMIUM_OVERRIDE": "premium"}}"#
        )

        #expect(decision.rejectionReason == nil)
        #expect(decision.effectiveEnvironment["AISS_DEBUG_PREMIUM_OVERRIDE"] == "premium")
    }

    // MARK: - Consume-always semantics

    @Test func runIsAllowedOnlyWhenRequestFileWasConsumed() {
        #expect(
            BetaDeviceTestPlanRequestChannel.allowsRun(
                after: .movedToProcessed(URL(fileURLWithPath: "/tmp/processed.json"))
            )
        )
        #expect(
            BetaDeviceTestPlanRequestChannel.allowsRun(
                after: .deletedAfterMoveFailure(detail: "move failed")
            )
        )
        #expect(
            !BetaDeviceTestPlanRequestChannel.allowsRun(
                after: .failed(detail: "could not move or delete")
            )
        )
    }
}

struct BetaDeviceTestPlanRequestInboxTests {
    private func makeInbox() throws -> BetaDeviceTestPlanRequestInbox {
        let documents = FileManager.default.temporaryDirectory
            .appendingPathComponent("plan-request-inbox-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: true)
        return BetaDeviceTestPlanRequestInbox(documentsDirectory: documents)
    }

    @Test func returnsNilWhenNoRequestFileExists() throws {
        let inbox = try makeInbox()
        defer { try? FileManager.default.removeItem(at: inbox.documentsDirectory) }

        #expect(inbox.takeRequestFile() == nil)
    }

    @Test func movesRequestFileToProcessedAfterRead() throws {
        let inbox = try makeInbox()
        defer { try? FileManager.default.removeItem(at: inbox.documentsDirectory) }
        let requestData = Data(#"{"schema_version": 1}"#.utf8)
        try FileManager.default.createDirectory(
            at: inbox.inboxDirectoryURL,
            withIntermediateDirectories: true
        )
        try requestData.write(to: inbox.requestFileURL)

        let taken = try #require(inbox.takeRequestFile())

        #expect(taken.requestFile == .contents(requestData))
        #expect(!FileManager.default.fileExists(atPath: inbox.requestFileURL.path))
        guard case .movedToProcessed(let processedURL) = taken.consumption else {
            Issue.record("expected movedToProcessed, got \(taken.consumption)")
            return
        }
        #expect(FileManager.default.fileExists(atPath: processedURL.path))
        #expect(processedURL.deletingLastPathComponent().path == inbox.processedDirectoryURL.path)
        #expect(processedURL.lastPathComponent.hasPrefix("plan-request-"))
        #expect(processedURL.lastPathComponent.hasSuffix(".json"))
        #expect(try Data(contentsOf: processedURL) == requestData)
    }

    @Test func secondTakeAfterConsumeFindsNothing() throws {
        let inbox = try makeInbox()
        defer { try? FileManager.default.removeItem(at: inbox.documentsDirectory) }
        try FileManager.default.createDirectory(
            at: inbox.inboxDirectoryURL,
            withIntermediateDirectories: true
        )
        try Data(#"{"schema_version": 1}"#.utf8).write(to: inbox.requestFileURL)

        #expect(inbox.takeRequestFile() != nil)
        #expect(inbox.takeRequestFile() == nil)
    }

    @Test func processedFilenameEmbedsUTCTimestamp() {
        let filename = BetaDeviceTestPlanRequestInbox.processedFilename(
            now: Date(timeIntervalSince1970: 0)
        )

        #expect(filename.hasPrefix("plan-request-19700101T000000Z-"))
        #expect(filename.hasSuffix(".json"))
    }
}
#endif
