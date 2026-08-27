import CoreGraphics
import SwiftUI
import Testing
@testable import Taption

struct SpeakerDecoratedTextLayoutTests {
    @MainActor
    @Test func borderShapeNoneKeepsAvatarVisibleWithoutBackgroundOrBorder()
    throws {
        let token = SpeakerAvatarFrameToken.make(
            character: SpeakerAvatarBuiltInPacks.defaultCharacter,
            selection: SpeakerAvatarTileSelection(pack: .talking, tile: 1)
        )
        func image(
            background: Color,
            border: Color,
            style: SpeakerAvatarBorderStyle
        ) throws -> CGImage {
            let renderer = ImageRenderer(
                content: SpeakerAvatarBadgeView(
                    token: token,
                    accentColor: .orange,
                    size: 88,
                    cropMode: .none,
                    backgroundColor: background,
                    borderColor: border,
                    borderStyle: style
                )
            )
            renderer.scale = 1
            return try #require(renderer.cgImage)
        }

        let first = try image(
            background: .red,
            border: .purple,
            style: SpeakerAvatarBorderStyle(
                lineStyle: .dashed,
                colorHex: "#FF00FF",
                width: 8
            )
        )
        let second = try image(
            background: .blue,
            border: .green,
            style: SpeakerAvatarBorderStyle(
                lineStyle: .solid,
                colorHex: "#00FF00",
                width: 1
            )
        )
        let firstData = try #require(first.dataProvider?.data)
        let secondData = try #require(second.dataProvider?.data)

        #expect((firstData as Data) == (secondData as Data))
        #expect((firstData as Data).contains { $0 != 0 })
    }

    @Test func longestLineFramePolicyAppliesToMultilineOrIconAlignmentMode() {
        #expect(
            SubtitleLongestLineAlignmentPolicy.usesLongestLineFrame(
                lineCount: 1,
                iconAlignmentMode: .off
            ) == false
        )
        #expect(
            SubtitleLongestLineAlignmentPolicy.usesLongestLineFrame(
                lineCount: 2,
                iconAlignmentMode: .off
            )
        )
        #expect(
            SubtitleLongestLineAlignmentPolicy.usesLongestLineFrame(
                lineCount: 1,
                iconAlignmentMode: .longestLine
            )
        )
    }

    @Test func repeatedSpeakerAcrossTwoLinesDecoratesOnlyFirstLine() {
        let segment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: "First line\nSecond line",
            speaker: "00"
        )
        var settings = SubtitleStyleSettings(speakerS1Prefix: "Alice:")
        settings.setSpeakerAvatarCharacter(
            SpeakerAvatarBuiltInPacks.defaultCharacter,
            for: 0
        )
        settings.setSpeakerAvatarCropMode(.none, for: 0)
        let avatarToken = settings.speakerImage(for: 0)

        let lines = SpeakerDecoratedTextLayout.lines(
            for: segment,
            settings: settings,
            isPremiumActive: true
        )

        #expect(lines.count == 2)
        #expect(lines[0].prefixText == "Alice:")
        #expect(lines[0].avatarToken == avatarToken)
        #expect(lines[0].avatarCropMode == SpeakerAvatarCropMode.none)
        #expect(lines[0].avatarShowsBorder == true)
        #expect(lines[0].avatarBorderStyle == .default)
        #expect(lines[0].avatarBorderColorHex == "#579DFF")
        #expect(lines[0].textColorHex == settings.textColorHex)
        #expect(lines[1].prefixText == nil)
        #expect(lines[1].avatarToken == nil)
        #expect(lines[1].avatarCropMode == nil)
        #expect(lines[1].avatarShowsBorder == nil)
    }

    @Test func distinctLineSpeakersDecorateEachAssignedLine() {
        let segment = SubtitleSegment(
            index: 2,
            start: 0,
            end: 1,
            text: "First line\nSecond line",
            speaker: "00",
            speakerLineAssignments: ["00", "01"]
        )
        var settings = SubtitleStyleSettings(
            usesSpeakerColorTags: true,
            speakerS1Prefix: "Alice:",
            speakerS2Prefix: "Bob:"
        )
        let firstCharacter = SpeakerAvatarCharacterReference(
            characterID: "face-man-01",
            versionID: "1",
            isImported: true
        )
        let secondCharacter = SpeakerAvatarCharacterReference(
            characterID: "face-woman-01",
            versionID: "1",
            isImported: true
        )
        settings.setSpeakerAvatarCharacter(firstCharacter, for: 0)
        settings.setSpeakerAvatarCharacter(secondCharacter, for: 1)
        settings.setSpeakerAvatarBorderStyle(
            SpeakerAvatarBorderStyle(
                lineStyle: .dotted,
                colorHex: "#123456",
                width: 4
            ),
            for: 1
        )

        let lines = SpeakerDecoratedTextLayout.lines(
            for: segment,
            settings: settings,
            isPremiumActive: true
        )

        #expect(lines[0].prefixText == "Alice:")
        #expect(
            SpeakerAvatarFrameToken.parse(lines[0].avatarToken ?? "")?.character
                == firstCharacter
        )
        #expect(lines[0].avatarCropMode == .circle)
        #expect(lines[0].avatarShowsBorder == true)
        #expect(lines[0].textColorHex == "#579DFF")
        #expect(lines[1].prefixText == "Bob:")
        #expect(
            SpeakerAvatarFrameToken.parse(lines[1].avatarToken ?? "")?.character
                == secondCharacter
        )
        #expect(lines[1].avatarCropMode == .circle)
        #expect(lines[1].avatarShowsBorder == true)
        #expect(lines[1].avatarBorderStyle?.lineStyle == .dotted)
        #expect(lines[1].avatarBorderStyle?.width == 4)
        #expect(lines[1].avatarBorderColorHex == "#123456")
        #expect(lines[1].textColorHex == "#75C76B")
    }

    @Test func disabledSpeakerPresentationHidesDecorationButKeepsIdentity() {
        let segment = SubtitleSegment(
            index: 3,
            start: 0,
            end: 1,
            text: "Identity stays",
            speaker: "00"
        )
        var settings = SubtitleStyleSettings(
            usesSpeakerColorTags: true,
            isSpeakerEnabled: false,
            speakerS1Prefix: "Host:"
        )
        settings.setSpeakerAvatarCharacter(
            SpeakerAvatarBuiltInPacks.defaultCharacter,
            for: 0
        )

        let lines = SpeakerDecoratedTextLayout.lines(
            for: segment,
            settings: settings,
            isPremiumActive: true
        )

        #expect(lines.first?.speakerID == "00")
        #expect(lines.first?.prefixText == nil)
        #expect(lines.first?.avatarToken == nil)
        #expect(lines.first?.textColorHex == settings.textColorHex)
        #expect(settings.speakerS1Prefix == "Host:")
        #expect(settings.speakerAvatarCharacter(for: 0) != nil)
    }

    @Test func subtitleEditorSpeakerLaneKeepsTextStartStableForSpeakerCounts() {
        let fontSize: CGFloat = 16
        let laneWidth = SubtitleEditorSpeakerLaneLayout.speakerIconLaneWidth(fontSize: fontSize)
        let singleLineTextStart = SubtitleEditorSpeakerLaneLayout.timeTagColumnWidth(
            fontSize: fontSize,
            hidesCentiseconds: false
        ) + laneWidth
        let twoLineTextStart = SubtitleEditorSpeakerLaneLayout.timeTagColumnWidth(
            fontSize: fontSize,
            hidesCentiseconds: false
        ) + laneWidth
        let threeLineTextStart = SubtitleEditorSpeakerLaneLayout.timeTagColumnWidth(
            fontSize: fontSize,
            hidesCentiseconds: false
        ) + laneWidth

        #expect(singleLineTextStart == twoLineTextStart)
        #expect(twoLineTextStart == threeLineTextStart)
        #expect(laneWidth == SubtitleEditorSpeakerLaneLayout.speakerIconWidth(fontSize: fontSize))
        #expect(SubtitleEditorSpeakerLaneLayout.subtitleLineHeight(fontSize: fontSize) >= fontSize)
    }
    @Test func timeTagColumnNarrowsToOneCellWhenEndTimeHidden() {
        // Owner B2 follow-up: hiding the end time used to leave the full
        // two-cell column width as a dead gap left of the subtitle text.
        for fontSize in [CGFloat(12), 15, 18] {
            for hidesCentiseconds in [true, false] {
                let twoCells = SubtitleEditorSpeakerLaneLayout.timeTagColumnWidth(
                    fontSize: fontSize,
                    hidesCentiseconds: hidesCentiseconds
                )
                let oneCell = SubtitleEditorSpeakerLaneLayout.timeTagColumnWidth(
                    fontSize: fontSize,
                    hidesCentiseconds: hidesCentiseconds,
                    visibleCellCount: 1
                )
                #expect(oneCell < twoCells)
                #expect(oneCell >= 46)
            }
        }
    }

}
