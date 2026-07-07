import XCTest
@testable import Taption

/// Behavior-preservation tests for the ContentViewModel strangler-fig slice 1:
/// codec-route diagnostics extracted into a stateless `CodecRouteDiagnostics`
/// type, with `ContentViewModel` keeping forwarding statics.
final class CodecRouteDiagnosticsTests: XCTestCase {
    func testMediaCodecContainerMapping() {
        switch CodecRouteDiagnostics.mediaCodecContainer(for: .mp4) {
        case .mp4: break
        default: XCTFail(".mp4 export format should map to .mp4 container")
        }
        switch CodecRouteDiagnostics.mediaCodecContainer(for: .mov) {
        case .mov: break
        default: XCTFail(".mov export format should map to .mov container")
        }
    }

    func testAutomationFieldsAreCodecRoutePrefixed() {
        let fields = CodecRouteDiagnostics.automationFields(
            sourceCodecLabel: "h264",
            outputContainer: .mp4
        )
        XCTAssertFalse(fields.isEmpty, "codec route diagnostics should emit fields")
        XCTAssertTrue(
            fields.keys.allSatisfy { $0.hasPrefix("codec_route_") },
            "all diagnostic keys must be namespaced under codec_route_"
        )
    }

    func testAppendingPreservesBaseKeysAndAddsCodecRouteKeys() {
        let base: [String: AutomationLogValue] = ["existing_key": .string("keep")]
        let merged = CodecRouteDiagnostics.appendingAutomationFields(
            to: base,
            sourceCodecLabel: "hevc",
            outputContainer: .mov
        )
        XCTAssertNotNil(merged["existing_key"], "base fields must be preserved")
        XCTAssertGreaterThan(merged.count, base.count, "codec route fields must be added")
        XCTAssertTrue(merged.keys.contains { $0.hasPrefix("codec_route_") })
    }

    func testForwardingFacadeMatchesExtractedType() {
        // Strangler-fig behavior preservation: the ContentViewModel forwarding
        // facade must emit the same field keys as the extracted type.
        let direct = CodecRouteDiagnostics.automationFields(sourceCodecLabel: "h264")
        let forwarded = ContentViewModel.codecRouteAutomationFields(sourceCodecLabel: "h264")
        XCTAssertEqual(Set(direct.keys), Set(forwarded.keys))
    }
}
