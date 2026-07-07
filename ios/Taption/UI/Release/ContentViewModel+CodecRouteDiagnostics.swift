import Foundation

// MARK: - Codec Route Diagnostics (forwarding facade)
//
// The stateless logic now lives in `CodecRouteDiagnostics` (Core/Codecs) so it
// can be unit-tested without a `ContentViewModel` instance. These thin statics
// preserve the existing call sites (including Dex-owned `+MediaOpen`) unchanged;
// remove them in a later coordinated pass once every caller migrates to
// `CodecRouteDiagnostics` directly.
extension ContentViewModel {
    nonisolated static func mediaCodecContainer(
        for outputFormat: EditorInterfaceSettings.VideoExportFormat
    ) -> MediaCodecContainer {
        CodecRouteDiagnostics.mediaCodecContainer(for: outputFormat)
    }

    nonisolated static func codecRouteAutomationFields(
        sourceCodecLabel: String?,
        outputContainer: MediaCodecContainer = .mp4,
        requestedMode: MediaCodecRouteMode = .automatic,
        hardwareSupport: MediaCodecHardwareSupportProfile = MediaCodecCapabilityProbe.currentHardwareSupport()
    ) -> [String: AutomationLogValue] {
        CodecRouteDiagnostics.automationFields(
            sourceCodecLabel: sourceCodecLabel,
            outputContainer: outputContainer,
            requestedMode: requestedMode,
            hardwareSupport: hardwareSupport
        )
    }

    nonisolated static func appendingCodecRouteAutomationFields(
        to fields: [String: AutomationLogValue],
        sourceCodecLabel: String?,
        outputContainer: MediaCodecContainer = .mp4,
        requestedMode: MediaCodecRouteMode = .automatic,
        hardwareSupport: MediaCodecHardwareSupportProfile = MediaCodecCapabilityProbe.currentHardwareSupport()
    ) -> [String: AutomationLogValue] {
        CodecRouteDiagnostics.appendingAutomationFields(
            to: fields,
            sourceCodecLabel: sourceCodecLabel,
            outputContainer: outputContainer,
            requestedMode: requestedMode,
            hardwareSupport: hardwareSupport
        )
    }
}
