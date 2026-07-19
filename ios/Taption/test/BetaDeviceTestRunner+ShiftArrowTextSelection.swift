import Foundation

#if DEBUG
extension ContentViewModel {
    func performShiftArrowTextSelectionBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        var startedFields = betaDeviceTestFields(configuration: configuration)
        startedFields["workflow"] = .string("shift_arrow_text_selection")
        startedFields["stage"] = .string("started")
        logAutomation("shift_arrow_text_selection_started", fields: startedFields)
        proofLogger.log("shift_arrow_text_selection_started", fields: startedFields)

        clearBetaDeviceTestBlockingSurfaces(proofLogger: proofLogger)
        _ = prepareBetaDeviceTestMedia(
            mediaURL: configuration.mediaURL,
            duration: configuration.duration,
            pairedSubtitleURL: configuration.pairedSubtitleURL
        )
        try? await Task.sleep(nanoseconds: 1_000_000_000)

        let segmentID = subtitles.first(where: { !$0.isGap })?.id
        var selectionPassed = false
        var selectionLatencyMilliseconds = 0
        if let segmentID {
            selectedSubtitleID = segmentID
            let result = await requestBetaDeviceTestShiftArrowSelectionProbe(
                segmentID: segmentID
            )
            selectionPassed = result.passed
            selectionLatencyMilliseconds = result.latencyMilliseconds
        }

        var assertionFields = betaDeviceTestFields(configuration: configuration)
        assertionFields["assertion"] = .string(
            "real_device_shift_arrow_text_selection"
        )
        assertionFields["status"] = .string(selectionPassed ? "ok" : "failed")
        assertionFields["segment_id"] = .string(segmentID?.uuidString ?? "")
        assertionFields["latency_ms"] = .int(selectionLatencyMilliseconds)
        assertionFields["editing_surface"] = .string(
            betaDeviceTestEditModeProbeSurface
        )
        assertionFields["editor_is_editing"] = .bool(
            betaDeviceTestEditModeProbeEditorIsEditing
        )
        assertionFields["active_text_view_is_first_responder"] = .bool(
            betaDeviceTestEditModeProbeTextResponder
        )
        assertionFields["shift_arrow_selection_passed"] = .bool(
            betaDeviceTestEditModeProbeShiftSelectionPassed
        )
        assertionFields["shift_backward_range"] = .string(
            betaDeviceTestEditModeProbeShiftBackwardRange
        )
        assertionFields["shift_forward_range"] = .string(
            betaDeviceTestEditModeProbeShiftForwardRange
        )
        assertionFields["shift_document_start_range"] = .string(
            betaDeviceTestEditModeProbeShiftDocumentStartRange
        )
        assertionFields["shift_document_end_range"] = .string(
            betaDeviceTestEditModeProbeShiftDocumentEndRange
        )
        logAutomation("beta_device_test_assertion", fields: assertionFields)
        proofLogger.log("beta_device_test_assertion", fields: assertionFields)

        await captureBetaDeviceTestVisualSnapshot(
            label: "shift_arrow_text_selection",
            configuration: configuration,
            proofLogger: proofLogger,
            skipsWhenEditorNotFrontSurface: true
        )

        var completedFields = assertionFields
        completedFields["workflow"] = .string("shift_arrow_text_selection")
        completedFields["elapsed_sec"] = .double(
            ProcessInfo.processInfo.systemUptime - startedUptime
        )
        completedFields["assertion_count"] = .int(1)
        completedFields["assertion_failure_count"] = .int(
            selectionPassed ? 0 : 1
        )
        completedFields["status"] = .string(selectionPassed ? "ok" : "failed")
        logAutomation(
            "shift_arrow_text_selection_completed",
            fields: completedFields
        )
        proofLogger.log(
            "shift_arrow_text_selection_completed",
            fields: completedFields
        )
        logAutomation("beta_device_test_completed", fields: completedFields)
        proofLogger.log("beta_device_test_completed", fields: completedFields)
    }
}
#endif
