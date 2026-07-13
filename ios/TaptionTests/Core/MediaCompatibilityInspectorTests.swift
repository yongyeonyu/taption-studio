import Testing
@testable import Taption

struct MediaCompatibilityInspectorTests {
    @Test func fourCCMappingAcceptsContainerLittleAndBigEndianValues() {
        #expect(MediaCompatibilityInspector.codec(fromFourCC: fourCCLittle("VP80")) == .vp8)
        #expect(MediaCompatibilityInspector.codec(fromFourCC: fourCCLittle("VP90")) == .vp9)
        #expect(MediaCompatibilityInspector.codec(fromFourCC: fourCCLittle("AV01")) == .av1)
        #expect(MediaCompatibilityInspector.codec(fromFourCC: fourCCLittle("hvc1")) == .hevc)
        #expect(MediaCompatibilityInspector.codec(fromFourCC: fourCCLittle("avc1")) == .h264)
        #expect(MediaCompatibilityInspector.codec(fromFourCC: fourCCBig("VP90")) == .vp9)
        #expect(MediaCompatibilityInspector.codec(fromFourCC: fourCCLittle("jpeg")) == .unknown)
    }

    private func fourCCLittle(_ value: String) -> Int {
        let bytes = Array(value.utf8)
        return bytes.enumerated().reduce(0) { result, entry in
            result | (Int(entry.element) << (entry.offset * 8))
        }
    }

    private func fourCCBig(_ value: String) -> Int {
        value.utf8.reduce(0) { ($0 << 8) | Int($1) }
    }
}
