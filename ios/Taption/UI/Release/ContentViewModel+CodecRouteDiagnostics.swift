import Foundation

extension ContentViewModel {
    nonisolated static func mediaCodecContainer(
        for outputFormat: EditorInterfaceSettings.VideoExportFormat
    ) -> MediaCodecContainer {
        switch outputFormat {
        case .mp4:
            return .mp4
        case .mov:
            return .mov
        }
    }

    nonisolated static func codecRouteAutomationFields(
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

    nonisolated static func appendingCodecRouteAutomationFields(
        to fields: [String: AutomationLogValue],
        sourceCodecLabel: String?,
        outputContainer: MediaCodecContainer = .mp4,
        requestedMode: MediaCodecRouteMode = .automatic,
        hardwareSupport: MediaCodecHardwareSupportProfile = MediaCodecCapabilityProbe.currentHardwareSupport()
    ) -> [String: AutomationLogValue] {
        var result = fields
        for (key, value) in codecRouteAutomationFields(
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
