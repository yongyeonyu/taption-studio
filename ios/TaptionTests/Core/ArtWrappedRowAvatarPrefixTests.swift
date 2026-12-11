import Foundation
import Testing
@testable import Taption

/// ARTWRP1209: when an art caption's ordinary line wraps into several rows,
/// only the first row of that line keeps the avatar and the speaker prefix.
struct ArtWrappedRowAvatarPrefixTests {
    @Test func wrappedSourceLineKeepsAvatarAndPrefixOnlyOnFirstRow() {
        let prefixStyle = SubtitlePrefixStylePresentation.resolve(
            settings: SubtitleStyleSettings.desktopDefault,
            speakerID: nil
        )
        let sourceLines = [
            SubtitleVideoExportRenderedLine(
                lineIndex: 0,
                text: "(art)",
                avatarToken: nil,
                avatarCropMode: nil,
                avatarShowsBorder: false,
                speakerColorHex: nil
            ),
            SubtitleVideoExportRenderedLine(
                lineIndex: 1,
                text: "Alice: a long ordinary line that wraps",
                avatarToken: "avatar-alice",
                avatarCropMode: .circle,
                avatarShowsBorder: true,
                avatarBackgroundColorHex: "#112233",
                avatarBorderColorHex: "#445566",
                speakerColorHex: "#FF0000",
                textColorHex: "#00FF00",
                prefixText: "Alice:",
                prefixStyle: prefixStyle
            ),
        ]
        let rows = [
            FeaturePhoneArtFont.Row(sourceLine: 0, text: "(art)"),
            FeaturePhoneArtFont.Row(sourceLine: 1, text: "Alice: a long"),
            FeaturePhoneArtFont.Row(sourceLine: 1, text: "ordinary line"),
            FeaturePhoneArtFont.Row(sourceLine: 1, text: "that wraps"),
        ]

        let lines = SubtitleVideoExportRenderer.artRenderedLines(rows: rows, sourceLines: sourceLines)

        #expect(lines.map(\.lineIndex) == [0, 1, 2, 3])
        #expect(lines.map(\.text) == rows.map(\.text))
        #expect(lines[1].avatarToken == "avatar-alice")
        #expect(lines[1].avatarCropMode == .circle)
        #expect(lines[1].avatarShowsBorder)
        #expect(lines[1].prefixText == "Alice:")
        #expect(lines[1].prefixStyle == prefixStyle)
        for continuation in lines[2...] {
            #expect(continuation.avatarToken == nil)
            #expect(continuation.avatarCropMode == nil)
            #expect(continuation.avatarShowsBorder == false)
            #expect(continuation.avatarBackgroundColorHex == nil)
            #expect(continuation.avatarBorderColorHex == nil)
            #expect(continuation.prefixText == nil)
            #expect(continuation.prefixStyle == nil)
            #expect(continuation.speakerColorHex == "#FF0000")
            #expect(continuation.textColorHex == "#00FF00")
        }
    }
}
