import Foundation

#if DEBUG
extension ContentViewModel {
    func requestBetaDeviceTestSoftwareKeyboardProbe(
        segmentID: UUID,
        timeout: TimeInterval = 2.0
    ) async -> (passed: Bool, latencyMilliseconds: Int) {
        betaDeviceTestEditModeProbeStatus = "requested"
        betaDeviceTestEditModeProbeSurface = ""
        betaDeviceTestEditModeProbeKeyboardHeight = 0
        betaDeviceTestEditModeProbeKeyboardVisible = false
        betaDeviceTestEditModeProbeHardwareKeyboardActive = false
        betaDeviceTestEditModeProbeEditorIsEditing = false
        betaDeviceTestEditModeProbeRetentionActive = false
        betaDeviceTestEditModeProbeActiveRegistration = false
        betaDeviceTestEditModeProbeFocusedRegistration = false
        betaDeviceTestEditModeProbeTextResponder = false
        betaDeviceTestEditModeProbeRetentionResponder = false
        betaDeviceTestEditModeProbeSegmentID = segmentID

        let startedUptime = ProcessInfo.processInfo.systemUptime
        betaDeviceTestEditModeProbeRequestID = UUID()
        while betaDeviceTestEditModeProbeStatus == "requested",
              ProcessInfo.processInfo.systemUptime - startedUptime < timeout {
            try? await Task.sleep(nanoseconds: 50_000_000)
        }

        let latencyMilliseconds = Int(
            ((ProcessInfo.processInfo.systemUptime - startedUptime) * 1_000).rounded()
        )
        let passed = betaDeviceTestEditModeProbeStatus == "ok"
            && betaDeviceTestEditModeProbeSurface == "subtitleEditor"
            && betaDeviceTestEditModeProbeKeyboardVisible
            && betaDeviceTestEditModeProbeKeyboardHeight > 80
            && !betaDeviceTestEditModeProbeHardwareKeyboardActive
            && betaDeviceTestEditModeProbeEditorIsEditing
            && (
                betaDeviceTestEditModeProbeActiveRegistration
                    || betaDeviceTestEditModeProbeRetentionActive
            )
        return (passed, latencyMilliseconds)
    }

    func betaDeviceTestSoftwareKeyboardProbeFields() -> [String: AutomationLogValue] {
        [
            "probe_status": .string(betaDeviceTestEditModeProbeStatus),
            "probe_surface": .string(betaDeviceTestEditModeProbeSurface),
            "keyboard_height": .double(betaDeviceTestEditModeProbeKeyboardHeight),
            "software_keyboard_visible": .bool(betaDeviceTestEditModeProbeKeyboardVisible),
            "hardware_keyboard_active": .bool(
                betaDeviceTestEditModeProbeHardwareKeyboardActive
            ),
            "editor_is_editing": .bool(betaDeviceTestEditModeProbeEditorIsEditing),
            "keyboard_retention_active": .bool(betaDeviceTestEditModeProbeRetentionActive),
            "has_active_text_input_registration": .bool(
                betaDeviceTestEditModeProbeActiveRegistration
            ),
            "has_focused_text_input_registration": .bool(
                betaDeviceTestEditModeProbeFocusedRegistration
            ),
            "active_text_view_is_first_responder": .bool(
                betaDeviceTestEditModeProbeTextResponder
            ),
            "retention_responder_is_first_responder": .bool(
                betaDeviceTestEditModeProbeRetentionResponder
            )
        ]
    }
}
#endif
