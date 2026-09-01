import Foundation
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

    @MainActor
    @Test func renamedMatroskaFixtureStillUsesContentDerivedInspection() async throws {
        let fixture = try #require(
            Bundle.main.url(
                forResource: "taption_test_sample_av1_opus",
                withExtension: "webm"
            )
        )
        let renamed = FileManager.default.temporaryDirectory
            .appendingPathComponent("renamed-\(UUID().uuidString).mp4")
        try FileManager.default.copyItem(at: fixture, to: renamed)
        defer { try? FileManager.default.removeItem(at: renamed) }

        #expect(MediaContainerSniffer.container(at: renamed) == "mkv")
        let inspection = try await MediaCompatibilityInspector.inspect(url: renamed)
        #expect(inspection.codec == .av1)
        #expect(inspection.audioChannels == 2)
    }

    @Test func isoBaseMediaSignatureOverridesMisleadingWebMExtension() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("renamed-\(UUID().uuidString).webm")
        try Data([0, 0, 0, 24] + Array("ftypisom".utf8)).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        #expect(MediaContainerSniffer.container(at: url) == "mp4")
        #expect(!MediaContainerSniffer.isMatroska(at: url))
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
