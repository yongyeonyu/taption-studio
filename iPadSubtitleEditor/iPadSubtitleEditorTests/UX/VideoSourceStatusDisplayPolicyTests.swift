import CoreGraphics
import Testing
@testable import iPadSubtitleEditor

struct VideoSourceStatusDisplayPolicyTests {
    @Test func wideWidthKeepsFullInfoAndFilename() {
        let content = VideoSourceStatusDisplayPolicy.content(
            infoText: "3840x2160 | 59.94fps",
            sourceName: "subtitle_bench_60s_1080p.mp4",
            availableWidth: 220
        )

        #expect(content.infoText == "3840x2160 | 59.94fps")
        #expect(content.sourceNameText == "subtitle_bench_60s_1080p.mp4")
        #expect(content.usesTruncatedSourceName == false)
    }

    @Test func mediumWidthDropsInfoButKeepsExtensionAwareIdentifier() {
        let content = VideoSourceStatusDisplayPolicy.content(
            infoText: "3840x2160 | 59.94fps",
            sourceName: "subtitle_bench_60s_1080p.mp4",
            availableWidth: 148
        )

        #expect(content.infoText == nil)
        #expect(content.sourceNameText == "subtitle_be...mp4")
        #expect(content.usesTruncatedSourceName)
    }

    @Test func narrowWidthKeepsLeadingFilenameIdentity() {
        let content = VideoSourceStatusDisplayPolicy.content(
            infoText: "3840x2160 | 59.94fps",
            sourceName: "subtitle_bench_60s_1080p.mp4",
            availableWidth: 120
        )

        #expect(content.infoText == nil)
        #expect(content.sourceNameText == "subtitle_...")
        #expect(content.usesTruncatedSourceName)
    }

    @Test func emptyFilenameFallsBackToInfoText() {
        let content = VideoSourceStatusDisplayPolicy.content(
            infoText: "3840x2160 | 59.94fps",
            sourceName: "",
            availableWidth: 120
        )

        #expect(content.infoText == nil)
        #expect(content.sourceNameText == "3840x2160 | 59.94fps")
        #expect(content.usesTruncatedSourceName == false)
    }
}
