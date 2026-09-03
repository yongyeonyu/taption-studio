import Foundation

/// Pure, stateless codec-route diagnostic helpers extracted out of
/// `ContentViewModel` (ContentViewModel strangler-fig slice 1).
///
/// These compute automation-log fields and container mapping from parameters
/// only, so they are unit-testable without a `ContentViewModel` instance and
/// carry no view-model coupling. `ContentViewModel` keeps thin forwarding
/// statics so existing call sites are unchanged; those forwards can be removed
/// in a later coordinated pass once no owned extension still references them.
///
/// `nonisolated` is required: the project builds with
/// `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, and these helpers are called
/// from non-main-actor contexts (transcode / export / device-test paths), so
/// they must match the original `nonisolated static` isolation.
nonisolated enum CodecRouteDiagnostics {
    static func mediaCodecContainer(
        for outputFormat: EditorInterfaceSettings.VideoExportFormat
    ) -> MediaCodecContainer {
        switch outputFormat {
        case .mp4:
            return .mp4
        case .mov:
            return .mov
        case .webmAV1:
            return .webm
        }
    }

    static func automationFields(
        sourceCodecLabel: String?,
        outputContainer: MediaCodecContainer = .mp4,
        requestedMode: MediaCodecRouteMode = .automatic,
        hardwareSupport: MediaCodecHardwareSupportProfile = MediaCodecCapabilityProbe.currentHardwareSupport()
    ) -> [String: AutomationLogValue] {
        let selection = MediaCodecRouteOwner.routeSelection(
            sourceCodecLabel: sourceCodecLabel,
            outputContainer: outputContainer,
            requestedMode: requestedMode,
            hardwareSupport: hardwareSupport
        )

        return MediaCodecRouteOwner.diagnosticFields(for: selection)
            .reduce(into: [:]) { fields, element in
                fields["codec_route_\(element.key)"] = .string(element.value)
            }
    }

    static func appendingAutomationFields(
        to fields: [String: AutomationLogValue],
        sourceCodecLabel: String?,
        outputContainer: MediaCodecContainer = .mp4,
        requestedMode: MediaCodecRouteMode = .automatic,
        hardwareSupport: MediaCodecHardwareSupportProfile = MediaCodecCapabilityProbe.currentHardwareSupport()
    ) -> [String: AutomationLogValue] {
        var result = fields
        for (key, value) in automationFields(
            sourceCodecLabel: sourceCodecLabel,
            outputContainer: outputContainer,
            requestedMode: requestedMode,
            hardwareSupport: hardwareSupport
        ) {
            result[key] = value
        }
        return result
    }
}
